/*
 * x8-gps - GNSS/LOC bring-up client for the Meizu X8 (m1852) over QMI.
 *
 * qmicli's LOC commands only set the session id on LocStart; the stock GPS
 * HAL also enables intermediate reports, periodic fixes and the full event
 * mask. This client mirrors that init sequence, then prints NMEA sentences,
 * position reports and engine state changes until SIGINT.
 *
 * The modem's GNSS engine lives in the MSS firmware (same as the LTE path);
 * the mainline side only needs this QMI/LOC client. QRTR node 0 is the modem.
 *
 * Build on device:
 *   gcc -O2 -o x8-gps x8-gps.c $(pkg-config --cflags --libs qmi-glib glib-2.0)
 * Run:
 *   ./x8-gps          (ctrl-c to stop; sends LocStop first)
 */

#include <glib.h>
#include <libqmi-glib.h>
#include <signal.h>
#include <stdio.h>
#include <string.h>

#define QMI_NODE_ID 0
#define QMI_TIMEOUT 10
#define GPS_SESSION 1

/* POSITION_REPORT | GNSS_SATELLITE_INFO | NMEA | ENGINE_STATE | FIX_SESSION_STATE */
#define GPS_EVENT_MASK (0x1 | 0x2 | 0x4 | 0x80 | 0x100)

static GMainLoop *main_loop;
static QmiDevice *device;
static QmiClientLoc *loc_client;
static guint alloc_retries;

static void alloc_client (QmiDevice *dev);
static void client_new_ready (QmiDevice *dev, GAsyncResult *res, gpointer user_data);
static void device_new_ready (GObject *source, GAsyncResult *res, gpointer user_data);
static void set_operation_mode (void);
static void set_nmea_types (void);
static void start_session (void);
static void stop_session (void);

static void
nmea_indication (QmiClientLoc *client, QmiIndicationLocNmeaOutput *output,
                 gpointer user_data)
{
    const gchar *nmea = NULL;

    if (qmi_indication_loc_nmea_output_get_nmea_string (output, &nmea, NULL) && nmea) {
        fputs (nmea, stdout);
        if (nmea[0] && nmea[strlen (nmea) - 1] != '\n')
            fputc ('\n', stdout);
        fflush (stdout);
    }
}

static void
engine_state_indication (QmiClientLoc *client, QmiIndicationLocEngineStateOutput *output,
                         gpointer user_data)
{
    QmiLocEngineState state;

    if (qmi_indication_loc_engine_state_output_get_engine_state (output, &state, NULL))
        g_printerr ("[engine] state=%u\n", (guint) state);
    else
        g_printerr ("[engine] state indication (unparsed)\n");
}

static void
position_report_indication (QmiClientLoc *client, QmiIndicationLocPositionReportOutput *output,
                            gpointer user_data)
{
    gdouble lat = 0, lon = 0;
    GArray *sats = NULL;
    guint nsats = 0;
    gboolean have_pos;

    have_pos = qmi_indication_loc_position_report_output_get_latitude (output, &lat, NULL) &&
               qmi_indication_loc_position_report_output_get_longitude (output, &lon, NULL);
    if (qmi_indication_loc_position_report_output_get_satellites_used (output, &sats, NULL) && sats)
        nsats = sats->len;
    if (sats)
        g_array_unref (sats);

    if (have_pos)
        g_printerr ("[position] lat=%.7f lon=%.7f sats=%u\n", lat, lon, nsats);
    else
        g_printerr ("[position] report without fix (sats=%u)\n", nsats);
}

static void
stop_ready (QmiClientLoc *client, GAsyncResult *res, gpointer user_data)
{
    GError *error = NULL;

    if (!qmi_client_loc_stop_finish (client, res, &error)) {
        g_printerr ("LocStop failed: %s\n", error->message);
        g_error_free (error);
    } else {
        g_printerr ("[gps] session stopped\n");
    }
    g_main_loop_quit (main_loop);
}

static void
stop_session (void)
{
    QmiMessageLocStopInput *input = qmi_message_loc_stop_input_new ();

    if (qmi_message_loc_stop_input_set_session_id (input, GPS_SESSION, NULL))
        qmi_client_loc_stop (loc_client, input, QMI_TIMEOUT, NULL,
                             (GAsyncReadyCallback) stop_ready, NULL);
    else
        g_main_loop_quit (main_loop);
    qmi_message_loc_stop_input_unref (input);
}

static void
sigint_handler (int sig)
{
    g_printerr ("\n[gps] stopping...\n");
    stop_session ();
}

static void
start_ready (QmiClientLoc *client, GAsyncResult *res, gpointer user_data)
{
    GError *error = NULL;
    QmiMessageLocStartOutput *output;

    output = qmi_client_loc_start_finish (client, res, &error);
    if (!output) {
        g_printerr ("LocStart failed: %s\n", error->message);
        g_error_free (error);
        g_main_loop_quit (main_loop);
        return;
    }
    qmi_message_loc_start_output_unref (output);
    g_printerr ("[gps] session %d started (NMEA/position/engine events on)\n",
                GPS_SESSION);
}

static void
start_session (void)
{
    QmiMessageLocStartInput *input = qmi_message_loc_start_input_new ();
    GError *error = NULL;
    gboolean ok;

    ok = qmi_message_loc_start_input_set_session_id (input, GPS_SESSION, &error) &&
         qmi_message_loc_start_input_set_fix_recurrence_type (
             input, QMI_LOC_FIX_RECURRENCE_TYPE_REQUEST_PERIODIC_FIXES, &error) &&
         qmi_message_loc_start_input_set_intermediate_report_state (
             input, QMI_LOC_INTERMEDIATE_REPORT_STATE_ENABLE, &error) &&
         qmi_message_loc_start_input_set_minimum_interval_between_position_reports (
             input, 1000, &error);
    if (!ok) {
        g_printerr ("LocStart input: %s\n", error->message);
        g_error_free (error);
        qmi_message_loc_start_input_unref (input);
        g_main_loop_quit (main_loop);
        return;
    }

    qmi_client_loc_start (loc_client, input, QMI_TIMEOUT, NULL,
                          (GAsyncReadyCallback) start_ready, NULL);
    qmi_message_loc_start_input_unref (input);
}

static void
nmea_types_ready (QmiClientLoc *client, GAsyncResult *res, gpointer user_data)
{
    GError *error = NULL;
    QmiMessageLocSetNmeaTypesOutput *output;

    output = qmi_client_loc_set_nmea_types_finish (client, res, &error);
    if (!output) {
        g_printerr ("SetNmeaTypes failed: %s\n", error->message);
        g_error_free (error);
        g_main_loop_quit (main_loop);
        return;
    }
    qmi_message_loc_set_nmea_types_output_unref (output);
    start_session ();
}

static void
set_nmea_types (void)
{
    QmiMessageLocSetNmeaTypesInput *input = qmi_message_loc_set_nmea_types_input_new ();

    if (!qmi_message_loc_set_nmea_types_input_set_nmea_types (
            input, (QmiLocNmeaType) QMI_LOC_NMEA_TYPE_ALL, NULL)) {
        g_printerr ("SetNmeaTypes input failed\n");
        qmi_message_loc_set_nmea_types_input_unref (input);
        g_main_loop_quit (main_loop);
        return;
    }
    qmi_client_loc_set_nmea_types (loc_client, input, QMI_TIMEOUT, NULL,
                                   (GAsyncReadyCallback) nmea_types_ready, NULL);
    qmi_message_loc_set_nmea_types_input_unref (input);
}

static void
operation_mode_ready (QmiClientLoc *client, GAsyncResult *res, gpointer user_data)
{
    GError *error = NULL;
    QmiMessageLocSetOperationModeOutput *output;

    output = qmi_client_loc_set_operation_mode_finish (client, res, &error);
    if (!output) {
        g_printerr ("SetOperationMode failed: %s\n", error->message);
        g_error_free (error);
        g_main_loop_quit (main_loop);
        return;
    }
    qmi_message_loc_set_operation_mode_output_unref (output);
    set_nmea_types ();
}

static void
set_operation_mode (void)
{
    QmiMessageLocSetOperationModeInput *input = qmi_message_loc_set_operation_mode_input_new ();

    if (!qmi_message_loc_set_operation_mode_input_set_operation_mode (
            input, QMI_LOC_OPERATION_MODE_STANDALONE, NULL)) {
        g_printerr ("SetOperationMode input failed\n");
        qmi_message_loc_set_operation_mode_input_unref (input);
        g_main_loop_quit (main_loop);
        return;
    }
    qmi_client_loc_set_operation_mode (loc_client, input, QMI_TIMEOUT, NULL,
                                       (GAsyncReadyCallback) operation_mode_ready, NULL);
    qmi_message_loc_set_operation_mode_input_unref (input);
}

static void
register_events_ready (QmiClientLoc *client, GAsyncResult *res, gpointer user_data)
{
    GError *error = NULL;
    QmiMessageLocRegisterEventsOutput *output;

    output = qmi_client_loc_register_events_finish (client, res, &error);
    if (!output) {
        g_printerr ("RegisterEvents failed: %s\n", error->message);
        g_error_free (error);
        g_main_loop_quit (main_loop);
        return;
    }
    qmi_message_loc_register_events_output_unref (output);
    set_operation_mode ();
}

static void
alloc_client (QmiDevice *dev)
{
    qmi_device_allocate_client (dev, QMI_SERVICE_LOC, QMI_CID_NONE, QMI_TIMEOUT,
                                NULL, (GAsyncReadyCallback) client_new_ready, NULL);
}

static gboolean
retry_alloc (gpointer dev)
{
    alloc_client ((QmiDevice *) dev);
    return G_SOURCE_REMOVE;
}

static void
client_new_ready (QmiDevice *dev, GAsyncResult *res, gpointer user_data)
{
    GError *error = NULL;
    QmiMessageLocRegisterEventsInput *input;

    loc_client = (QmiClientLoc *) qmi_device_allocate_client_finish (dev, res, &error);
    if (!loc_client) {
        alloc_retries++;
        g_printerr ("LOC client allocation failed (%s), retry %u in 2s\n",
                    error->message, alloc_retries);
        g_error_free (error);
        g_timeout_add_seconds (2, retry_alloc, dev);
        return;
    }

    g_printerr ("[gps] LOC client allocated\n");

    g_signal_connect (loc_client, "nmea", G_CALLBACK (nmea_indication), NULL);
    g_signal_connect (loc_client, "position-report",
                      G_CALLBACK (position_report_indication), NULL);
    g_signal_connect (loc_client, "engine-state",
                      G_CALLBACK (engine_state_indication), NULL);

    input = qmi_message_loc_register_events_input_new ();
    if (!qmi_message_loc_register_events_input_set_event_registration_mask (
            input, (QmiLocEventRegistrationFlag) GPS_EVENT_MASK, NULL)) {
        g_printerr ("RegisterEvents input failed\n");
        qmi_message_loc_register_events_input_unref (input);
        g_main_loop_quit (main_loop);
        return;
    }
    qmi_client_loc_register_events (loc_client, input, QMI_TIMEOUT, NULL,
                                    (GAsyncReadyCallback) register_events_ready, NULL);
    qmi_message_loc_register_events_input_unref (input);
}

static void
device_open_ready (QmiDevice *dev, GAsyncResult *res, gpointer user_data)
{
    GError *error = NULL;

    if (!qmi_device_open_finish (dev, res, &error)) {
        g_printerr ("failed to open QMI device: %s\n", error->message);
        g_error_free (error);
        g_main_loop_quit (main_loop);
        return;
    }
    alloc_client (dev);
}

static void
node_ready (QrtrBus *bus, GAsyncResult *res, gpointer user_data)
{
    QrtrNode *node;
    GError *error = NULL;

    node = qrtr_bus_wait_for_node_finish (bus, res, &error);
    if (!node) {
        g_printerr ("QRTR node %d not found: %s\n", QMI_NODE_ID, error->message);
        g_error_free (error);
        g_main_loop_quit (main_loop);
        return;
    }
    qmi_device_new_from_node (node, NULL,
                              (GAsyncReadyCallback) device_new_ready, NULL);
}

static void
bus_new_ready (GObject *source, GAsyncResult *res, gpointer user_data)
{
    QrtrBus *bus;
    GError *error = NULL;

    bus = qrtr_bus_new_finish (res, &error);
    if (!bus) {
        g_printerr ("cannot open QRTR bus: %s\n", error->message);
        g_error_free (error);
        g_main_loop_quit (main_loop);
        return;
    }
    qrtr_bus_wait_for_node (bus, QMI_NODE_ID, 5000, NULL,
                            (GAsyncReadyCallback) node_ready, NULL);
}

static void
device_new_ready (GObject *source, GAsyncResult *res, gpointer user_data)
{
    GError *error = NULL;

    device = qmi_device_new_finish (res, &error);
    if (!device) {
        g_printerr ("failed to create QMI device: %s\n", error->message);
        g_error_free (error);
        g_main_loop_quit (main_loop);
        return;
    }
    qmi_device_open (device, QMI_DEVICE_OPEN_FLAGS_NONE, QMI_TIMEOUT, NULL,
                     (GAsyncReadyCallback) device_open_ready, NULL);
}

int
main (int argc, char **argv)
{
    struct sigaction sa;

    memset (&sa, 0, sizeof (sa));
    sa.sa_handler = sigint_handler;
    sigaction (SIGINT, &sa, NULL);
    sigaction (SIGTERM, &sa, NULL);

    main_loop = g_main_loop_new (NULL, FALSE);
    qrtr_bus_new (3000, NULL, (GAsyncReadyCallback) bus_new_ready, NULL);
    g_main_loop_run (main_loop);
    return 0;
}

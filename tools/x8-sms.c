/*
 * x8-sms - read and receive SMS over QMI on the Meizu X8 (m1852).
 *
 * qmicli has no WMS read command, so this fills the gap. It talks to the
 * modem directly over QRTR and uses two WMS operations:
 *
 *   Raw Read     - pull PDU records out of the SIM
 *   Event Report - the unsolicited indication the modem sends when a new
 *                  message arrives while we hold a WMS client
 *
 * Both need a WMS client that stays registered. Holding the client open is
 * also what makes the modem actually deliver messages: with no client the
 * SMS routes stay transfer-only and the message is dropped on arrival.
 *
 * Usage:
 *   x8-sms list       read every stored PDU out of the SIM and exit
 *   x8-sms watch      stay attached and print incoming messages
 *
 * This program is read-only with respect to the network: it never sends a
 * message, never opens a data call, and never dials.
 */

#include <glib.h>
#include <libqmi-glib.h>
#include <stdio.h>
#include <string.h>

#define QMI_NODE_ID 0
#define QMI_TIMEOUT 10
#define SMS_SLOTS   10

static GMainLoop *main_loop;
static QmiDevice *device;
static QmiClientWms *wms_client;
static guint pending_reads;
static guint alloc_retries;

static void send_raw_read (guint record);
static void device_new_ready (GObject *source, GAsyncResult *res, gpointer user_data);
static void alloc_client (QmiDevice *dev);

static void
print_hex (const guint8 *data, guint len)
{
    for (guint i = 0; i < len; i++)
        g_print ("%02X", data[i]);
    g_print ("\n");
}

/* Best-effort 7-bit GSM 03.38 decode of an SMS-DELIVER TPDU. Anything the
 * decoder does not understand still prints as raw hex, so no information is
 * lost when this misparses. */
static gchar *
decode_gsm7 (const guint8 *data, guint len)
{
    GString *out = g_string_new (NULL);
    guint bit = 0;

    while (bit + 7 <= len * 8) {
        guint byte = bit / 8;
        guint shift = bit % 8;
        guint val = (data[byte] >> shift);

        if (shift > 1 && byte + 1 < len)
            val |= (data[byte + 1] << (8 - shift));

        val &= 0x7F;

        /* GSM 03.38 basic alphabet */
        if (val == 0x00) g_string_append_c (out, '@');
        else if (val == 0x01) g_string_append_c (out, '$');
        else if (val == 0x02) g_string_append_c (out, '_');
        else if (val == 0x10) g_string_append_c (out, '\n');
        else if (val == 0x11) g_string_append_c (out, ' ');
        else if (val >= 0x20 && val <= 0x5A) g_string_append_c (out, (gchar) val);
        else if (val >= 0x61 && val <= 0x7A) g_string_append_c (out, (gchar) val);
        else if (val == 0x1B) { /* escape - skip the following char */ }
        else g_string_append_c (out, '.');

        bit += 7;
    }

    return g_string_free (out, FALSE);
}

/* Semi-octet (BCD) digits as used by the address and timestamp fields. */
static gchar *
unpack_bcd (const guint8 *data, guint digits)
{
    GString *out = g_string_new (NULL);
    guint i;

    for (i = 0; i < digits; i++) {
        guint nib = (i % 2) ? (data[i / 2] >> 4) : (data[i / 2] & 0x0F);

        if (nib == 0x0F)
            break;
        g_string_append_c (out, (gchar) ('0' + nib));
    }

    return g_string_free (out, FALSE);
}

/* Pull the user data out of an SMS-DELIVER TPDU and decode it. The layout is
 * fixed by 3GPP TS 23.040: SMSC length + SMSC, then the first octet, OA, PID,
 * DCS, SCTS, UDL and finally the user data. */
static void
describe_pdu (const guint8 *pdu, guint len)
{
    guint pos, smsc_len, oa_len, oa_toa, dcs, udl, ud_start;

    g_print ("  PDU: ");
    print_hex (pdu, len);

    if (len < 2)
        return;

    smsc_len = pdu[0];
    pos = 1 + smsc_len;
    if (pos + 1 >= len)
        return;

    pos++;                      /* first octet */
    if (pos >= len)
        return;

    oa_len = pdu[pos];
    oa_toa = (pos + 1 < len) ? pdu[pos + 1] : 0;
    pos += 2 + (oa_len + 1) / 2; /* length + TON/NPI + packed digits */
    if (pos + 2 + 7 > len)
        return;

    if (oa_len) {
        guint oa_bytes = (oa_len + 1) / 2;
        const guint8 *oa = pdu + pos - oa_bytes;

        if ((oa_toa & 0x70) == 0x50) {
            /* Alphanumeric originator (e.g. "bilibili" gateway "Qsms"):
             * the address is GSM 7-bit packed, not BCD digits. */
            gchar *alpha = decode_gsm7 (oa, oa_bytes);

            g_print ("  from: %s\n", alpha);
            g_free (alpha);
        } else {
            gchar *digits = unpack_bcd (oa, oa_len);

            g_print ("  from: %s%s\n",
                     (oa_toa & 0x70) == 0x10 ? "+" : "", digits);
            g_free (digits);
        }
    }

    pos += 1;                    /* PID */
    dcs = pdu[pos++];
    {
        gchar *scts = unpack_bcd (pdu + pos, 12);

        if (scts[0]) {
            g_print ("  time: 20%.2s-%.2s-%.2s %.2s:%.2s:%.2s\n",
                     scts, scts + 2, scts + 4, scts + 6, scts + 8, scts + 10);
        }
        g_free (scts);
    }
    pos += 7;                    /* SCTS */
    if (pos >= len)
        return;

    udl = pdu[pos++];
    ud_start = pos;

    if (dcs & 0x08) {
        /* UCS2: UDL is the number of octets, and any trailing padding after
         * the message must not be decoded into NUL characters. */
        guint ud_bytes = udl;

        if (ud_start + ud_bytes > len)
            ud_bytes = len - ud_start;

        if (ud_bytes >= 2) {
            gchar *utf8 = g_convert ((const gchar *) pdu + ud_start,
                                     ud_bytes & ~1u,
                                     "UTF-8", "UTF-16BE", NULL, NULL, NULL);
            if (utf8) {
                g_print ("  text: %s\n", utf8);
                g_free (utf8);
            }
        }
    } else {
        guint ud_bytes = (udl * 7 + 7) / 8;
        gchar *text;

        if (ud_start + ud_bytes > len)
            ud_bytes = len - ud_start;

        text = decode_gsm7 (pdu + ud_start, ud_bytes);
        g_print ("  text: %s\n", text);
        g_free (text);
    }
}

static void
handle_event_report (QmiClientWms *client,
                     QmiIndicationWmsEventReportOutput *output)
{
    GArray *transfer = NULL;
    GError *error = NULL;

    g_print ("\n=== incoming SMS ===\n");

    /* "transfer-route-mt-message" is what arrives for a normal MT SMS that the
     * modem passes to the host rather than storing itself. */
    if (qmi_indication_wms_event_report_output_get_transfer_route_mt_message (
            output, NULL, NULL, NULL, &transfer, &error)) {
        if (transfer && transfer->len)
            describe_pdu ((const guint8 *) transfer->data, transfer->len);
        if (transfer)
            g_array_unref (transfer);
    } else if (error) {
        g_error_free (error);
        error = NULL;
    }

    /* "mt-message" only reports where the modem stored it; read it back. */
    {
        QmiWmsStorageType storage;
        guint32 index;

        if (qmi_indication_wms_event_report_output_get_mt_message (
                output, &storage, &index, &error)) {
            g_print ("  stored in %s at index %u\n",
                     storage == QMI_WMS_STORAGE_TYPE_UIM ? "UIM" : "ME", index);
            send_raw_read (index);
        } else if (error) {
            g_error_free (error);
            error = NULL;
        }
    }

    fflush (stdout);
}

static gboolean
maybe_quit (gpointer unused)
{
    if (pending_reads == 0) {
        g_main_loop_quit (main_loop);
        return G_SOURCE_REMOVE;
    }
    return G_SOURCE_CONTINUE;
}

static void
raw_read_ready (QmiClientWms *client, GAsyncResult *res, gpointer user_data)
{
    QmiMessageWmsRawReadOutput *output;
    GError *error = NULL;
    guint record = GPOINTER_TO_UINT (user_data);

    output = qmi_client_wms_raw_read_finish (client, res, &error);
    if (!output) {
        g_printerr ("record %u: raw read failed: %s\n", record, error->message);
        g_error_free (error);
    } else {
        if (!qmi_message_wms_raw_read_output_get_result (output, &error)) {
            g_print ("record %u: empty (%s)\n", record, error->message);
            g_error_free (error);
        } else {
            GArray *raw = NULL;
            QmiWmsMessageTagType tag;
            QmiWmsMessageFormat fmt;

            if (qmi_message_wms_raw_read_output_get_raw_message_data (
                    output, &tag, &fmt, &raw, &error)) {
                g_print ("record %u:\n", record);
                if (raw && raw->len)
                    describe_pdu ((const guint8 *) raw->data, raw->len);
                if (raw)
                    g_array_unref (raw);
            } else {
                g_print ("record %u: no data (%s)\n", record, error->message);
                g_error_free (error);
            }
        }
        qmi_message_wms_raw_read_output_unref (output);
    }

    pending_reads--;
}

static void
send_raw_read (guint record)
{
    QmiMessageWmsRawReadInput *input;
    GError *error = NULL;

    input = qmi_message_wms_raw_read_input_new ();

    if (!qmi_message_wms_raw_read_input_set_message_mode (
            input, QMI_WMS_MESSAGE_MODE_GSM_WCDMA, &error) ||
        !qmi_message_wms_raw_read_input_set_message_memory_storage_id (
            input, QMI_WMS_STORAGE_TYPE_UIM, record, &error)) {
        g_printerr ("record %u: %s\n", record, error->message);
        g_error_free (error);
        qmi_message_wms_raw_read_input_unref (input);
        pending_reads--;
        return;
    }

    pending_reads++;
    qmi_client_wms_raw_read (wms_client, input, QMI_TIMEOUT, NULL,
                             (GAsyncReadyCallback) raw_read_ready,
                             GUINT_TO_POINTER (record));
    qmi_message_wms_raw_read_input_unref (input);
}

static gboolean
start_listing (gpointer unused)
{
    for (guint i = 1; i <= SMS_SLOTS; i++)
        send_raw_read (i);

    /* Poll for completion; the modem answers each read independently. */
    g_timeout_add (500, maybe_quit, NULL);
    return G_SOURCE_REMOVE;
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

    wms_client = qmi_device_allocate_client_finish (dev, res, &error);
    if (!wms_client) {
        /* A modem that is still transitioning to online answers Internal.
         * Never give up: this service must survive exactly the boot window
         * when the ordering is tightest, and a dead watcher means the modem
         * has no client and silently drops every incoming message. */
        alloc_retries++;
        g_printerr ("WMS client allocation failed (%s), retry %u in 2s\n",
                    error->message, alloc_retries);
        g_error_free (error);
        g_timeout_add_seconds (2, retry_alloc, dev);
        return;
    }

    g_print ("WMS client allocated\n");

    /* Registering this handler is what keeps the route from falling back to
     * transfer-only: the modem now has a client to deliver indications to. */
    g_signal_connect (wms_client, "event-report",
                      G_CALLBACK (handle_event_report), NULL);

    if (g_getenv ("X8_SMS_LIST")) {
        g_idle_add (start_listing, NULL);
    } else {
        g_print ("watching for incoming SMS (ctrl-c to stop)\n");
    }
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

    g_print ("QMI device open\n");
    alloc_client (dev);
}

static void
alloc_client (QmiDevice *dev)
{
    qmi_device_allocate_client (
        dev, QMI_SERVICE_WMS, QMI_CID_NONE, QMI_TIMEOUT, NULL,
        (GAsyncReadyCallback) client_new_ready, NULL);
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

    /* The modem advertises itself on node 0 in this setup. */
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

/* musl has no locale support, so glib's g_print() always converts UTF-8 to
 * the C locale charset and replaces every non-ASCII character with '*'.
 * Write the already-UTF-8 string through unchanged instead. */
static void
utf8_print (const gchar *s)
{
    fputs (s, stdout);
    fflush (stdout);
}

static void
utf8_printerr (const gchar *s)
{
    fputs (s, stderr);
    fflush (stderr);
}

int
main (int argc, char **argv)
{
    gboolean list = FALSE;

    g_set_print_handler (utf8_print);
    g_set_printerr_handler (utf8_printerr);

    if (argc > 1 && g_str_equal (argv[1], "list"))
        list = TRUE;
    else if (argc > 1 && !g_str_equal (argv[1], "watch")) {
        g_printerr ("usage: %s [list|watch]\n", argv[0]);
        return 1;
    }

    if (list)
        g_setenv ("X8_SMS_LIST", "1", TRUE);

    main_loop = g_main_loop_new (NULL, FALSE);

    qrtr_bus_new (3000, NULL, (GAsyncReadyCallback) bus_new_ready, NULL);

    g_main_loop_run (main_loop);
    return 0;
}

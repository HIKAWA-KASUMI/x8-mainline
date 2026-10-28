/*
 * x8-wdt-pet.c — arm the PM660 PON watchdog and keep feeding it.
 *
 * On the Meizu X8 (PM660 PON, mainline pm8916_wdt), arming this gives a
 * PMIC-level dead-man timer: if the APSS hangs (including the modem/ADSP
 * crash path that lands the SoC in the USB 900e crashdump state), the PMIC
 * resets the phone by itself.
 *
 * Build on device:   gcc -O2 -o x8-wdt-pet x8-wdt-pet.c
 * Run:               x8-wdt-pet [timeout_sec]      (default 60, feeds every 2s)
 * Disarm cleanly:    kill -TERM <pid>              (writes 'V', closes)
 * Trigger reset:     kill -9 <pid>                 (no more feeds -> reset)
 */
#include <fcntl.h>
#include <signal.h>
#include <stdio.h>
#include <stdlib.h>
#include <unistd.h>
#include <sys/ioctl.h>
#include <linux/watchdog.h>

static volatile sig_atomic_t stop;

static void on_sig(int sig)
{
	(void)sig;
	stop = 1;
}

int main(int argc, char **argv)
{
	int t = argc > 1 ? atoi(argv[1]) : 60;
	int fd, to;
	char v = 'V';

	if (t <= 0)
		t = 60;

	fd = open("/dev/watchdog", O_WRONLY);
	if (fd < 0) {
		perror("open /dev/watchdog");
		return 1;
	}

	to = t;
	if (ioctl(fd, WDIOC_SETTIMEOUT, &to) < 0)
		perror("WDIOC_SETTIMEOUT");
	if (ioctl(fd, WDIOC_GETTIMEOUT, &to) == 0)
		fprintf(stderr, "watchdog armed, timeout=%ds, feeding every 2s\n", to);

	signal(SIGTERM, on_sig);
	signal(SIGINT, on_sig);

	while (!stop) {
		if (write(fd, "\0", 1) != 1)
			perror("write");
		sleep(2);
	}

	/* magic close: disarm unless the process was SIGKILLed */
	if (write(fd, &v, 1) != 1)
		perror("write V");
	close(fd);
	fprintf(stderr, "watchdog disarmed\n");
	return 0;
}

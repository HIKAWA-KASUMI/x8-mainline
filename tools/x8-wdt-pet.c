/*
 * x8-wdt-pet.c — arm the PM660 PON watchdog and keep feeding it.
 *
 * On the Meizu X8 (PM660 PON, mainline pm8916_wdt), arming this gives a
 * PMIC-level dead-man timer: if the APSS hangs (including the modem/ADSP
 * crash path that lands the SoC in the USB 900e crashdump state), the PMIC
 * resets the phone by itself.
 *
 * Build on device:   gcc -O2 -o x8-wdt-pet x8-wdt-pet.c
 * Run:               x8-wdt-pet [timeout_sec] [device]   (default 60, /dev/watchdog1)
 * Disarm cleanly:    kill -TERM <pid>              (writes 'V', closes)
 * Trigger reset:     kill -9 <pid>                 (needs nowayout=1; see below)
 *
 * nowayout=0 by default: a plain close disarms the WD. To make kill -9 a
 * real dead-man test (and to protect unattended runs), first:
 *   echo 1 > /sys/class/watchdog/watchdog1/nowayout
 */
#include <fcntl.h>
#include <signal.h>
#include <stdio.h>
#include <time.h>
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
	const char *dev = argc > 2 ? argv[2] : "/dev/watchdog1";
	int fd, to;
	char v = 'V';

	if (t <= 0)
		t = 60;

	if (access(dev, F_OK) != 0) {
		dev = "/dev/watchdog";
		fd = open(dev, O_WRONLY);
	} else {
		fd = open(dev, O_WRONLY);
	}
	if (fd < 0) {
		perror(dev);
		return 1;
	}
	fprintf(stderr, "using %s\n", dev);

	to = t;
	if (ioctl(fd, WDIOC_SETTIMEOUT, &to) < 0)
		perror("WDIOC_SETTIMEOUT");
	if (ioctl(fd, WDIOC_GETTIMEOUT, &to) == 0)
		fprintf(stderr, "watchdog armed, timeout=%ds, feeding every 2s\n", to);

	signal(SIGTERM, on_sig);
	signal(SIGINT, on_sig);

	while (!stop) {
		struct timespec ts;
		clock_gettime(CLOCK_MONOTONIC, &ts);
		fprintf(stderr, "%.3f feed begin\n", ts.tv_sec + ts.tv_nsec / 1e9);
		if (write(fd, "\0", 1) != 1)
			perror("write");
		clock_gettime(CLOCK_MONOTONIC, &ts);
		fprintf(stderr, "%.3f feed ok\n", ts.tv_sec + ts.tv_nsec / 1e9);
		sleep(2);
	}

	/* magic close: disarm unless the process was SIGKILLed */
	if (write(fd, &v, 1) != 1)
		perror("write V");
	close(fd);
	fprintf(stderr, "watchdog disarmed\n");
	return 0;
}

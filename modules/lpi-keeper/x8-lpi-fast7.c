// SPDX-License-Identifier: GPL-2.0
/*
 * LPI pin keeper v7 + signal activity sampling.
 *
 * Keeps the stock X8 LPI pin muxes (as fast5/fast6) and additionally samples
 * the pad input value (VALUE reg bit0) of the I2S/PDM pins every period,
 * counting transitions and high samples. A toggling BCK/WS/MCLK shows up as
 * a large transition count in /sys/kernel/debug/x8-lpi-fast7/state.
 *
 * LPI TLMM:  base 0x62b40000, pin stride 0x1000, CFG +0x00, VALUE +0x04
 * MAIN TLMM: base 0x03400000, pin stride 0x1000, CFG +0x00, VALUE +0x04
 */
#include <linux/debugfs.h>
#include <linux/io.h>
#include <linux/module.h>
#include <linux/seq_file.h>
#include <linux/timer.h>

#define LPI_BASE	0x62b40000
#define LPI_SIZE	0x20000
#define TLMM_BASE	0x03400000
#define TLMM_SIZE	0x100000
#define PIN_STRIDE	0x1000

static int period_ms = 2;
module_param(period_ms, int, 0644);

struct pin_ent {
	unsigned int pin;
	bool main_tlmm;
	bool mux;		/* false: sample only (no mux write) */
	u32 func;
	u32 ds;
	bool oe;
};

/* order matters: index used in debugfs output */
static const struct pin_ent pins[] = {
	{ 8,  false, true,  3, 8, true },	/* LPI i2s1_clk  (SEC BCK) */
	{ 9,  false, true,  3, 8, true },	/* LPI i2s1_ws   (SEC WS)  */
	{ 10, false, true,  4, 8, true },	/* LPI i2s1_d0   (SD0)     */
	{ 11, false, true,  2, 8, true },	/* LPI i2s1_d1   (SD1)     */
	{ 18, false, true,  2, 4, true },	/* PDM clk */
	{ 19, false, true,  3, 4, true },	/* PDM sync */
	{ 20, false, true,  2, 8, true },	/* PDM tx */
	{ 21, false, true,  2, 4, false },	/* PDM rx */
	{ 23, false, true,  1, 4, false },	/* PDM rx */
	{ 25, false, true,  1, 4, false },	/* PDM rx */
	{ 79, true,  false, 0, 0, false },	/* main TLMM sec MCLK */
};

static void __iomem *lpi, *tlmm;
static struct timer_list tmr;
static unsigned long start_j;
static unsigned int writes, restores;
static unsigned int samples;
static unsigned int parks[ARRAY_SIZE(pins)];
static unsigned int trans[ARRAY_SIZE(pins)];
static unsigned int high[ARRAY_SIZE(pins)];
static unsigned int last_val[ARRAY_SIZE(pins)];
static u32 want_cfg[ARRAY_SIZE(pins)];
static u32 last_seen[ARRAY_SIZE(pins)];
static struct dentry *dbg_dir;

static void __iomem *pin_base(const struct pin_ent *p)
{
	return (p->main_tlmm ? tlmm : lpi) + PIN_STRIDE * p->pin;
}

static void check_and_write(struct timer_list *t)
{
	int i;

	samples++;
	for (i = 0; i < ARRAY_SIZE(pins); i++) {
		void __iomem *reg = pin_base(&pins[i]);
		u32 now;

		if (pins[i].mux) {
			u32 want = want_cfg[i];

			now = readl(reg);
			if (now != want) {
				writes++;
				parks[i]++;
				last_seen[i] = now;
				if (parks[i] == 1)
					pr_info("x8-lpi-fast7: gpio%u first park was=%08x want=%08x at %ums\n",
						pins[i].pin, now, want,
						jiffies_to_msecs(jiffies - start_j));
			} else {
				restores++;
			}
			writel(want, reg);
			writel(0, reg + 4);
		}

		now = readl(reg + 4) & BIT(0);
		if (now != last_val[i])
			trans[i]++;
		if (now)
			high[i]++;
		last_val[i] = now;
	}

	mod_timer(&tmr, jiffies + msecs_to_jiffies(period_ms));
}

static int state_show(struct seq_file *s, void *unused)
{
	int i;

	seq_printf(s, "samples=%u writes=%u restores=%u uptime=%ums\n",
		   samples, writes, restores,
		   jiffies_to_msecs(jiffies - start_j));
	for (i = 0; i < ARRAY_SIZE(pins); i++) {
		void __iomem *reg = pin_base(&pins[i]);
		u32 live = readl(reg);
		u32 val = readl(reg + 4) & BIT(0);

		seq_printf(s,
			   "gpio%-2u%s cfg_want=%08x cfg_live=%08x val=%u last=%u trans=%u high=%u parks=%u\n",
			   pins[i].pin, pins[i].main_tlmm ? "M" : "L",
			   want_cfg[i], live, val, last_val[i],
			   trans[i], high[i], parks[i]);
	}
	return 0;
}
DEFINE_SHOW_ATTRIBUTE(state);

static int __init fast_init(void)
{
	int i;

	lpi = ioremap(LPI_BASE, LPI_SIZE);
	tlmm = ioremap(TLMM_BASE, TLMM_SIZE);
	if (!lpi || !tlmm)
		return -ENOMEM;
	for (i = 0; i < ARRAY_SIZE(pins); i++) {
		u32 ds = pins[i].ds / 2 - 1;

		want_cfg[i] = (pins[i].func << 2) | (ds << 6) |
			      (pins[i].oe ? BIT(9) : 0);
		last_seen[i] = readl(pin_base(&pins[i]));
	}
	dbg_dir = debugfs_create_dir("x8-lpi-fast7", NULL);
	if (!IS_ERR_OR_NULL(dbg_dir)) {
		debugfs_create_file("state", 0444, dbg_dir, NULL, &state_fops);
		}
	start_j = jiffies;
	timer_setup(&tmr, check_and_write, 0);
	mod_timer(&tmr, jiffies + msecs_to_jiffies(period_ms));
	pr_info("x8-lpi-fast7: start period=%dms\n", period_ms);
	return 0;
}

static void __exit fast_exit(void)
{
	timer_delete_sync(&tmr);
	debugfs_remove_recursive(dbg_dir);
	iounmap(lpi);
	iounmap(tlmm);
}

module_init(fast_init);
module_exit(fast_exit);
MODULE_DESCRIPTION("Meizu X8 LPI mux keeper v7 + pad activity sampling");
MODULE_LICENSE("GPL");

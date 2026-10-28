savedcmd_src/tfa98xx.o := clang -Wp,-MMD,src/.tfa98xx.o.d -nostdinc -I/home/kasumi/meizu-x8-linux/work/ksrc/arch/arm64/include -I/home/kasumi/meizu-x8-linux/work/ksrc/arch/arm64/include/generated -I/home/kasumi/meizu-x8-linux/work/ksrc/include -I/home/kasumi/meizu-x8-linux/work/ksrc/include -I/home/kasumi/meizu-x8-linux/work/ksrc/arch/arm64/include/uapi -I/home/kasumi/meizu-x8-linux/work/ksrc/arch/arm64/include/generated/uapi -I/home/kasumi/meizu-x8-linux/work/ksrc/include/uapi -I/home/kasumi/meizu-x8-linux/work/ksrc/include/generated/uapi -include /home/kasumi/meizu-x8-linux/work/ksrc/include/linux/compiler-version.h -include /home/kasumi/meizu-x8-linux/work/ksrc/include/linux/kconfig.h -include /home/kasumi/meizu-x8-linux/work/ksrc/include/linux/compiler_types.h -D__KERNEL__ --target=aarch64-linux-gnu -fintegrated-as -Werror=unknown-warning-option -Werror=ignored-optimization-argument -Werror=option-ignored -Werror=unused-command-line-argument -mlittle-endian -DCC_USING_PATCHABLE_FUNCTION_ENTRY -DKASAN_SHADOW_SCALE_SHIFT= -fshort-wchar -funsigned-char -fno-common -fno-PIE -fno-strict-aliasing -std=gnu11 -fms-extensions -Wno-gnu -Wno-microsoft-anon-tag -mgeneral-regs-only -DCONFIG_CC_HAS_K_CONSTRAINT=1 -Wno-psabi -fno-asynchronous-unwind-tables -fno-unwind-tables -mbranch-protection=pac-ret+bti -Wa,-march=armv8.5-a -DARM64_ASM_ARCH='"armv8.5-a"' -DKASAN_SHADOW_SCALE_SHIFT= -fno-delete-null-pointer-checks -O2 -fstack-protector-strong -fno-omit-frame-pointer -fno-optimize-sibling-calls -enable-trivial-auto-var-init-zero-knowing-it-will-be-removed-from-clang -ftrivial-auto-var-init=zero -fpatchable-function-entry=4,2 -falign-functions=8 -fstrict-flex-arrays=3 -fno-strict-overflow -fno-stack-check -fno-builtin-wcslen -Wall -Wextra -Wundef -Werror=implicit-function-declaration -Werror=implicit-int -Werror=return-type -Werror=strict-prototypes -Wno-format-security -Wno-trigraphs -Wno-frame-address -Wno-address-of-packed-member -Wmissing-declarations -Wmissing-prototypes -Wframe-larger-than=2048 -Wno-type-limits -Wno-pointer-sign -Wcast-function-type -Wimplicit-fallthrough -Werror=date-time -Werror=incompatible-pointer-types -Wenum-conversion -Wunused -Wno-unused-but-set-variable -Wno-unused-const-variable -Wno-override-init -Wno-format -Wformat-extra-args -Wformat-invalid-specifier -Wformat-zero-length -Wnonnull -Wformat-insufficient-args -Wno-pointer-to-enum-cast -Wno-tautological-constant-out-of-range-compare -Wno-unaligned-access -Wno-enum-compare-conditional -Wno-missing-field-initializers -Wno-shift-negative-value -Wno-enum-enum-conversion -Wno-sign-compare -Wno-unused-parameter -g -gdwarf-5 -mstack-protector-guard=sysreg -mstack-protector-guard-reg=sp_el0 -mstack-protector-guard-offset=1208 -DTFA98XX_GIT_VERSIONS=\"\" -I././inc  -DMODULE  -DKBUILD_BASENAME='"tfa98xx"' -DKBUILD_MODNAME='"snd_soc_tfa98xx"' -D__KBUILD_MODNAME=snd_soc_tfa98xx -c -o src/tfa98xx.o src/tfa98xx.c  

source_src/tfa98xx.o := src/tfa98xx.c

deps_src/tfa98xx.o := \
    $(wildcard include/config/DEBUG_FS) \
    $(wildcard include/config/OF) \
  /home/kasumi/meizu-x8-linux/work/ksrc/include/linux/compiler-version.h \
    $(wildcard include/config/CC_VERSION_TEXT) \
  /home/kasumi/meizu-x8-linux/work/ksrc/include/linux/kconfig.h \
    $(wildcard include/config/CPU_BIG_ENDIAN) \
    $(wildcard include/config/BOOGER) \
    $(wildcard include/config/FOO) \
  /home/kasumi/meizu-x8-linux/work/ksrc/include/linux/compiler_types.h \
    $(wildcard include/config/DEBUG_INFO_BTF) \
    $(wildcard include/config/PAHOLE_HAS_BTF_TAG) \
    $(wildcard include/config/FUNCTION_ALIGNMENT) \
    $(wildcard include/config/CC_HAS_SANE_FUNCTION_ALIGNMENT) \
    $(wildcard include/config/X86_64) \
    $(wildcard include/config/ARM64) \
    $(wildcard include/config/LD_DEAD_CODE_DATA_ELIMINATION) \
    $(wildcard include/config/LTO_CLANG) \
    $(wildcard include/config/HAVE_ARCH_COMPILER_H) \
    $(wildcard include/config/KCSAN) \
    $(wildcard include/config/CC_HAS_ASSUME) \
    $(wildcard include/config/CC_HAS_COUNTED_BY) \
    $(wildcard include/config/FORTIFY_SOURCE) \
    $(wildcard include/config/UBSAN_BOUNDS) \
    $(wildcard include/config/CC_HAS_COUNTED_BY_PTR) \
    $(wildcard include/config/CC_HAS_MULTIDIMENSIONAL_NONSTRING) \
    $(wildcard include/config/CFI) \
    $(wildcard include/config/ARCH_USES_CFI_GENERIC_LLVM_PASS) \
    $(wildcard include/config/CC_HAS_BROKEN_COUNTED_BY_REF) \
    $(wildcard include/config/CC_HAS_ASM_INLINE) \
  /home/kasumi/meizu-x8-linux/work/ksrc/include/linux/compiler-context-analysis.h \
  /home/kasumi/meizu-x8-linux/work/ksrc/include/linux/compiler_attributes.h \
  /home/kasumi/meizu-x8-linux/work/ksrc/include/linux/compiler-clang.h \
    $(wildcard include/config/ARCH_USE_BUILTIN_BSWAP) \
    $(wildcard include/config/CLANG_VERSION) \
    $(wildcard include/config/CC_HAS_TYPEOF_UNQUAL) \
  /home/kasumi/meizu-x8-linux/work/ksrc/arch/arm64/include/asm/compiler.h \
    $(wildcard include/config/ARM64_PTR_AUTH_KERNEL) \
    $(wildcard include/config/ARM64_PTR_AUTH) \
    $(wildcard include/config/BUILTIN_RETURN_ADDRESS_STRIPS_PAC) \
  /home/kasumi/meizu-x8-linux/work/ksrc/include/linux/module.h \
    $(wildcard include/config/MODULES) \
    $(wildcard include/config/SYSFS) \
    $(wildcard include/config/MODULES_TREE_LOOKUP) \
    $(wildcard include/config/LIVEPATCH) \
    $(wildcard include/config/STACKTRACE_BUILD_ID) \
    $(wildcard include/config/ARCH_USES_CFI_TRAPS) \
    $(wildcard include/config/MODULE_SIG) \
    $(wildcard include/config/GENERIC_BUG) \
    $(wildcard include/config/KALLSYMS) \
    $(wildcard include/config/SMP) \
    $(wildcard include/config/TRACEPOINTS) \
    $(wildcard include/config/TREE_SRCU) \
    $(wildcard include/config/BPF_EVENTS) \
    $(wildcard include/config/DEBUG_INFO_BTF_MODULES) \
    $(wildcard include/config/JUMP_LABEL) \
    $(wildcard include/config/TRACING) \
    $(wildcard include/config/EVENT_TRACING) \
    $(wildcard include/config/DYNAMIC_FTRACE) \
    $(wildcard include/config/KPROBES) \
    $(wildcard include/config/HAVE_STATIC_CALL_INLINE) \
    $(wildcard include/config/KUNIT) \
    $(wildcard include/config/PRINTK_INDEX) \
    $(wildcard include/config/MODULE_UNLOAD) \
    $(wildcard include/config/CONSTRUCTORS) \
    $(wildcard include/config/FUNCTION_ERROR_INJECTION) \
    $(wildcard include/config/DYNAMIC_DEBUG_CORE) \
    $(wildcard include/config/MITIGATION_RETPOLINE) \
  /home/kasumi/meizu-x8-linux/work/ksrc/include/linux/list.h \
    $(wildcard include/config/LIST_HARDENED) \
    $(wildcard include/config/DEBUG_LIST) \
  /home/kasumi/meizu-x8-linux/work/ksrc/include/linux/container_of.h \
  /home/kasumi/meizu-x8-linux/work/ksrc/include/linux/build_bug.h \
  /home/kasumi/meizu-x8-linux/work/ksrc/include/linux/compiler.h \
    $(wildcard include/config/TRACE_BRANCH_PROFILING) \
    $(wildcard include/config/PROFILE_ALL_BRANCHES) \
    $(wildcard include/config/OBJTOOL) \
  /home/kasumi/meizu-x8-linux/work/ksrc/arch/arm64/include/asm/rwonce.h \
    $(wildcard include/config/LTO) \
  /home/kasumi/meizu-x8-linux/work/ksrc/include/asm-generic/rwonce.h \
  /home/kasumi/meizu-x8-linux/work/ksrc/include/linux/kasan-checks.h \
    $(wildcard include/config/KASAN_GENERIC) \
    $(wildcard include/config/KASAN_SW_TAGS) \
  /home/kasumi/meizu-x8-linux/work/ksrc/include/linux/types.h \
    $(wildcard include/config/HAVE_UID16) \
    $(wildcard include/config/UID16) \
    $(wildcard include/config/ARCH_DMA_ADDR_T_64BIT) \
    $(wildcard include/config/PHYS_ADDR_T_64BIT) \
    $(wildcard include/config/64BIT) \
    $(wildcard include/config/ARCH_32BIT_USTAT_F_TINODE) \
  /home/kasumi/meizu-x8-linux/work/ksrc/include/uapi/linux/types.h \
  /home/kasumi/meizu-x8-linux/work/ksrc/arch/arm64/include/generated/uapi/asm/types.h \
  /home/kasumi/meizu-x8-linux/work/ksrc/include/uapi/asm-generic/types.h \
  /home/kasumi/meizu-x8-linux/work/ksrc/include/asm-generic/int-ll64.h \
  /home/kasumi/meizu-x8-linux/work/ksrc/include/uapi/asm-generic/int-ll64.h \
  /home/kasumi/meizu-x8-linux/work/ksrc/arch/arm64/include/uapi/asm/bitsperlong.h \
  /home/kasumi/meizu-x8-linux/work/ksrc/include/asm-generic/bitsperlong.h \
  /home/kasumi/meizu-x8-linux/work/ksrc/include/uapi/asm-generic/bitsperlong.h \
  /home/kasumi/meizu-x8-linux/work/ksrc/include/uapi/linux/posix_types.h \
  /home/kasumi/meizu-x8-linux/work/ksrc/include/linux/stddef.h \
  /home/kasumi/meizu-x8-linux/work/ksrc/include/uapi/linux/stddef.h \
  /home/kasumi/meizu-x8-linux/work/ksrc/arch/arm64/include/uapi/asm/posix_types.h \
  /home/kasumi/meizu-x8-linux/work/ksrc/include/uapi/asm-generic/posix_types.h \
  /home/kasumi/meizu-x8-linux/work/ksrc/include/linux/kcsan-checks.h \
    $(wildcard include/config/KCSAN_WEAK_MEMORY) \
    $(wildcard include/config/KCSAN_IGNORE_ATOMICS) \
  /home/kasumi/meizu-x8-linux/work/ksrc/include/linux/poison.h \
    $(wildcard include/config/ILLEGAL_POINTER_VALUE) \
  /home/kasumi/meizu-x8-linux/work/ksrc/include/linux/const.h \
  /home/kasumi/meizu-x8-linux/work/ksrc/include/vdso/const.h \
  /home/kasumi/meizu-x8-linux/work/ksrc/include/uapi/linux/const.h \
  /home/kasumi/meizu-x8-linux/work/ksrc/arch/arm64/include/asm/barrier.h \
    $(wildcard include/config/ARM64_PSEUDO_NMI) \
  /home/kasumi/meizu-x8-linux/work/ksrc/arch/arm64/include/asm/alternative-macros.h \
  /home/kasumi/meizu-x8-linux/work/ksrc/include/vdso/bits.h \
  /home/kasumi/meizu-x8-linux/work/ksrc/arch/arm64/include/asm/cpucaps.h \
    $(wildcard include/config/ARM64_EPAN) \
    $(wildcard include/config/ARM64_SVE) \
    $(wildcard include/config/ARM64_SME) \
    $(wildcard include/config/ARM64_CNP) \
    $(wildcard include/config/ARM64_MTE) \
    $(wildcard include/config/ARM64_BTI) \
    $(wildcard include/config/ARM64_TLB_RANGE) \
    $(wildcard include/config/ARM64_POE) \
    $(wildcard include/config/ARM64_GCS) \
    $(wildcard include/config/ARM64_HAFT) \
    $(wildcard include/config/UNMAP_KERNEL_AT_EL0) \
    $(wildcard include/config/ARM64_ERRATUM_843419) \
    $(wildcard include/config/ARM64_ERRATUM_1742098) \
    $(wildcard include/config/ARM64_ERRATUM_2645198) \
    $(wildcard include/config/ARM64_ERRATUM_2658417) \
    $(wildcard include/config/CAVIUM_ERRATUM_23154) \
    $(wildcard include/config/NVIDIA_CARMEL_CNP_ERRATUM) \
    $(wildcard include/config/ARM64_WORKAROUND_REPEAT_TLBI) \
    $(wildcard include/config/ARM64_ERRATUM_3194386) \
    $(wildcard include/config/ARM64_ERRATUM_4193714) \
    $(wildcard include/config/HW_PERF_EVENTS) \
    $(wildcard include/config/ARM64_LSUI) \
  /home/kasumi/meizu-x8-linux/work/ksrc/arch/arm64/include/generated/asm/cpucap-defs.h \
  /home/kasumi/meizu-x8-linux/work/ksrc/arch/arm64/include/asm/insn-def.h \
  /home/kasumi/meizu-x8-linux/work/ksrc/arch/arm64/include/asm/brk-imm.h \
  /home/kasumi/meizu-x8-linux/work/ksrc/include/linux/stringify.h \
  /home/kasumi/meizu-x8-linux/work/ksrc/include/asm-generic/barrier.h \
  /home/kasumi/meizu-x8-linux/work/ksrc/include/linux/stat.h \
  /home/kasumi/meizu-x8-linux/work/ksrc/arch/arm64/include/asm/stat.h \
    $(wildcard include/config/COMPAT) \
  /home/kasumi/meizu-x8-linux/work/ksrc/arch/arm64/include/generated/uapi/asm/stat.h \
  /home/kasumi/meizu-x8-linux/work/ksrc/include/uapi/asm-generic/stat.h \
  /home/kasumi/meizu-x8-linux/work/ksrc/include/linux/time.h \
    $(wildcard include/config/POSIX_TIMERS) \
  /home/kasumi/meizu-x8-linux/work/ksrc/include/linux/cache.h \
    $(wildcard include/config/ARCH_HAS_CACHE_LINE_SIZE) \
  /home/kasumi/meizu-x8-linux/work/ksrc/include/uapi/linux/kernel.h \
  /home/kasumi/meizu-x8-linux/work/ksrc/include/uapi/linux/sysinfo.h \
  /home/kasumi/meizu-x8-linux/work/ksrc/include/vdso/cache.h \
  /home/kasumi/meizu-x8-linux/work/ksrc/arch/arm64/include/asm/cache.h \
    $(wildcard include/config/KASAN_HW_TAGS) \
  /home/kasumi/meizu-x8-linux/work/ksrc/include/linux/bitops.h \
  /home/kasumi/meizu-x8-linux/work/ksrc/include/linux/bits.h \
  /home/kasumi/meizu-x8-linux/work/ksrc/include/uapi/linux/bits.h \
  /home/kasumi/meizu-x8-linux/work/ksrc/include/linux/overflow.h \
  /home/kasumi/meizu-x8-linux/work/ksrc/include/linux/limits.h \
  /home/kasumi/meizu-x8-linux/work/ksrc/include/uapi/linux/limits.h \
  /home/kasumi/meizu-x8-linux/work/ksrc/include/vdso/limits.h \
  /home/kasumi/meizu-x8-linux/work/ksrc/include/linux/typecheck.h \
  /home/kasumi/meizu-x8-linux/work/ksrc/include/asm-generic/bitops/generic-non-atomic.h \
  /home/kasumi/meizu-x8-linux/work/ksrc/arch/arm64/include/asm/bitops.h \
  /home/kasumi/meizu-x8-linux/work/ksrc/include/asm-generic/bitops/builtin-__ffs.h \
  /home/kasumi/meizu-x8-linux/work/ksrc/include/asm-generic/bitops/builtin-ffs.h \
  /home/kasumi/meizu-x8-linux/work/ksrc/include/asm-generic/bitops/builtin-__fls.h \
  /home/kasumi/meizu-x8-linux/work/ksrc/include/asm-generic/bitops/builtin-fls.h \
  /home/kasumi/meizu-x8-linux/work/ksrc/include/asm-generic/bitops/ffz.h \
  /home/kasumi/meizu-x8-linux/work/ksrc/include/asm-generic/bitops/fls64.h \
  /home/kasumi/meizu-x8-linux/work/ksrc/include/asm-generic/bitops/sched.h \
  /home/kasumi/meizu-x8-linux/work/ksrc/include/asm-generic/bitops/hweight.h \
  /home/kasumi/meizu-x8-linux/work/ksrc/include/asm-generic/bitops/arch_hweight.h \
  /home/kasumi/meizu-x8-linux/work/ksrc/include/asm-generic/bitops/const_hweight.h \
  /home/kasumi/meizu-x8-linux/work/ksrc/include/asm-generic/bitops/atomic.h \
  /home/kasumi/meizu-x8-linux/work/ksrc/include/linux/atomic.h \
  /home/kasumi/meizu-x8-linux/work/ksrc/arch/arm64/include/asm/atomic.h \
  /home/kasumi/meizu-x8-linux/work/ksrc/arch/arm64/include/asm/cmpxchg.h \
  /home/kasumi/meizu-x8-linux/work/ksrc/arch/arm64/include/asm/lse.h \
  /home/kasumi/meizu-x8-linux/work/ksrc/arch/arm64/include/asm/atomic_ll_sc.h \
    $(wildcard include/config/CC_HAS_K_CONSTRAINT) \
  /home/kasumi/meizu-x8-linux/work/ksrc/include/linux/export.h \
    $(wildcard include/config/MODVERSIONS) \
    $(wildcard include/config/GENDWARFKSYMS) \
  /home/kasumi/meizu-x8-linux/work/ksrc/include/linux/linkage.h \
    $(wildcard include/config/ARCH_USE_SYM_ANNOTATIONS) \
  /home/kasumi/meizu-x8-linux/work/ksrc/arch/arm64/include/asm/linkage.h \
  /home/kasumi/meizu-x8-linux/work/ksrc/arch/arm64/include/asm/alternative.h \
  /home/kasumi/meizu-x8-linux/work/ksrc/include/linux/init.h \
    $(wildcard include/config/MEMORY_HOTPLUG) \
    $(wildcard include/config/HAVE_ARCH_PREL32_RELOCATIONS) \
  /home/kasumi/meizu-x8-linux/work/ksrc/arch/arm64/include/asm/atomic_lse.h \
  /home/kasumi/meizu-x8-linux/work/ksrc/include/linux/atomic/atomic-arch-fallback.h \
    $(wildcard include/config/GENERIC_ATOMIC64) \
  /home/kasumi/meizu-x8-linux/work/ksrc/include/linux/atomic/atomic-long.h \
  /home/kasumi/meizu-x8-linux/work/ksrc/include/linux/atomic/atomic-instrumented.h \
  /home/kasumi/meizu-x8-linux/work/ksrc/include/linux/instrumented.h \
    $(wildcard include/config/DEBUG_ATOMIC) \
    $(wildcard include/config/DEBUG_ATOMIC_LARGEST_ALIGN) \
  /home/kasumi/meizu-x8-linux/work/ksrc/include/linux/bug.h \
    $(wildcard include/config/PRINTK) \
    $(wildcard include/config/BUG_ON_DATA_CORRUPTION) \
  /home/kasumi/meizu-x8-linux/work/ksrc/arch/arm64/include/asm/bug.h \
  /home/kasumi/meizu-x8-linux/work/ksrc/arch/arm64/include/asm/asm-bug.h \
    $(wildcard include/config/DEBUG_BUGVERBOSE) \
  /home/kasumi/meizu-x8-linux/work/ksrc/include/asm-generic/bug.h \
    $(wildcard include/config/DEBUG_BUGVERBOSE_DETAILED) \
    $(wildcard include/config/BUG) \
    $(wildcard include/config/GENERIC_BUG_RELATIVE_POINTERS) \
  /home/kasumi/meizu-x8-linux/work/ksrc/include/linux/instrumentation.h \
    $(wildcard include/config/NOINSTR_VALIDATION) \
  /home/kasumi/meizu-x8-linux/work/ksrc/include/linux/once_lite.h \
  /home/kasumi/meizu-x8-linux/work/ksrc/include/linux/panic.h \
    $(wildcard include/config/PANIC_TIMEOUT) \
  /home/kasumi/meizu-x8-linux/work/ksrc/include/linux/stdarg.h \
  /home/kasumi/meizu-x8-linux/work/ksrc/include/linux/printk.h \
    $(wildcard include/config/MESSAGE_LOGLEVEL_DEFAULT) \
    $(wildcard include/config/CONSOLE_LOGLEVEL_DEFAULT) \
    $(wildcard include/config/CONSOLE_LOGLEVEL_QUIET) \
    $(wildcard include/config/EARLY_PRINTK) \
    $(wildcard include/config/DYNAMIC_DEBUG) \
  /home/kasumi/meizu-x8-linux/work/ksrc/include/linux/kern_levels.h \
  /home/kasumi/meizu-x8-linux/work/ksrc/include/linux/ratelimit_types.h \
  /home/kasumi/meizu-x8-linux/work/ksrc/include/uapi/linux/param.h \
  /home/kasumi/meizu-x8-linux/work/ksrc/arch/arm64/include/uapi/asm/param.h \
  /home/kasumi/meizu-x8-linux/work/ksrc/include/asm-generic/param.h \
    $(wildcard include/config/HZ) \
  /home/kasumi/meizu-x8-linux/work/ksrc/include/uapi/asm-generic/param.h \
  /home/kasumi/meizu-x8-linux/work/ksrc/include/linux/spinlock_types_raw.h \
    $(wildcard include/config/DEBUG_SPINLOCK) \
    $(wildcard include/config/DEBUG_LOCK_ALLOC) \
  /home/kasumi/meizu-x8-linux/work/ksrc/arch/arm64/include/asm/spinlock_types.h \
  /home/kasumi/meizu-x8-linux/work/ksrc/include/asm-generic/qspinlock_types.h \
    $(wildcard include/config/NR_CPUS) \
  /home/kasumi/meizu-x8-linux/work/ksrc/include/asm-generic/qrwlock_types.h \
  /home/kasumi/meizu-x8-linux/work/ksrc/arch/arm64/include/uapi/asm/byteorder.h \
  /home/kasumi/meizu-x8-linux/work/ksrc/include/linux/byteorder/little_endian.h \
  /home/kasumi/meizu-x8-linux/work/ksrc/include/uapi/linux/byteorder/little_endian.h \
  /home/kasumi/meizu-x8-linux/work/ksrc/include/linux/swab.h \
  /home/kasumi/meizu-x8-linux/work/ksrc/include/uapi/linux/swab.h \
  /home/kasumi/meizu-x8-linux/work/ksrc/arch/arm64/include/generated/uapi/asm/swab.h \
  /home/kasumi/meizu-x8-linux/work/ksrc/include/uapi/asm-generic/swab.h \
  /home/kasumi/meizu-x8-linux/work/ksrc/include/linux/byteorder/generic.h \
  /home/kasumi/meizu-x8-linux/work/ksrc/include/linux/lockdep_types.h \
    $(wildcard include/config/PROVE_RAW_LOCK_NESTING) \
    $(wildcard include/config/LOCKDEP) \
    $(wildcard include/config/LOCK_STAT) \
  /home/kasumi/meizu-x8-linux/work/ksrc/include/linux/dynamic_debug.h \
  /home/kasumi/meizu-x8-linux/work/ksrc/include/linux/jump_label.h \
    $(wildcard include/config/HAVE_ARCH_JUMP_LABEL_RELATIVE) \
  /home/kasumi/meizu-x8-linux/work/ksrc/include/linux/cleanup.h \
  /home/kasumi/meizu-x8-linux/work/ksrc/include/linux/err.h \
  /home/kasumi/meizu-x8-linux/work/ksrc/arch/arm64/include/generated/uapi/asm/errno.h \
  /home/kasumi/meizu-x8-linux/work/ksrc/include/uapi/asm-generic/errno.h \
  /home/kasumi/meizu-x8-linux/work/ksrc/include/uapi/asm-generic/errno-base.h \
  /home/kasumi/meizu-x8-linux/work/ksrc/include/linux/args.h \
  /home/kasumi/meizu-x8-linux/work/ksrc/arch/arm64/include/asm/jump_label.h \
  /home/kasumi/meizu-x8-linux/work/ksrc/arch/arm64/include/asm/insn.h \
  /home/kasumi/meizu-x8-linux/work/ksrc/include/linux/kmsan-checks.h \
    $(wildcard include/config/KMSAN) \
  /home/kasumi/meizu-x8-linux/work/ksrc/include/asm-generic/bitops/instrumented-atomic.h \
  /home/kasumi/meizu-x8-linux/work/ksrc/include/asm-generic/bitops/lock.h \
  /home/kasumi/meizu-x8-linux/work/ksrc/include/asm-generic/bitops/instrumented-lock.h \
  /home/kasumi/meizu-x8-linux/work/ksrc/include/asm-generic/bitops/non-atomic.h \
  /home/kasumi/meizu-x8-linux/work/ksrc/include/asm-generic/bitops/non-instrumented-non-atomic.h \
  /home/kasumi/meizu-x8-linux/work/ksrc/include/asm-generic/bitops/le.h \
  /home/kasumi/meizu-x8-linux/work/ksrc/include/asm-generic/bitops/ext2-atomic-setbit.h \
  /home/kasumi/meizu-x8-linux/work/ksrc/include/linux/kasan-enabled.h \
    $(wildcard include/config/ARCH_DEFER_KASAN) \
    $(wildcard include/config/KASAN) \
  /home/kasumi/meizu-x8-linux/work/ksrc/include/linux/static_key.h \
  /home/kasumi/meizu-x8-linux/work/ksrc/arch/arm64/include/asm/cputype.h \
  /home/kasumi/meizu-x8-linux/work/ksrc/arch/arm64/include/asm/sysreg.h \
    $(wildcard include/config/BROKEN_GAS_INST) \
    $(wildcard include/config/ARM64_PA_BITS_52) \
    $(wildcard include/config/ARM64_4K_PAGES) \
    $(wildcard include/config/ARM64_16K_PAGES) \
    $(wildcard include/config/ARM64_64K_PAGES) \
    $(wildcard include/config/AMPERE_ERRATUM_AC04_CPU_23) \
  /home/kasumi/meizu-x8-linux/work/ksrc/include/linux/kasan-tags.h \
  /home/kasumi/meizu-x8-linux/work/ksrc/arch/arm64/include/asm/gpr-num.h \
  /home/kasumi/meizu-x8-linux/work/ksrc/arch/arm64/include/generated/asm/sysreg-defs.h \
  /home/kasumi/meizu-x8-linux/work/ksrc/include/linux/bitfield.h \
  /home/kasumi/meizu-x8-linux/work/ksrc/arch/arm64/include/asm/mte-def.h \
  /home/kasumi/meizu-x8-linux/work/ksrc/include/linux/math64.h \
    $(wildcard include/config/ARCH_SUPPORTS_INT128) \
  /home/kasumi/meizu-x8-linux/work/ksrc/include/linux/math.h \
  /home/kasumi/meizu-x8-linux/work/ksrc/arch/arm64/include/generated/asm/div64.h \
  /home/kasumi/meizu-x8-linux/work/ksrc/include/asm-generic/div64.h \
    $(wildcard include/config/CC_OPTIMIZE_FOR_PERFORMANCE) \
  /home/kasumi/meizu-x8-linux/work/ksrc/include/vdso/math64.h \
  /home/kasumi/meizu-x8-linux/work/ksrc/include/linux/time64.h \
  /home/kasumi/meizu-x8-linux/work/ksrc/include/vdso/time64.h \
  /home/kasumi/meizu-x8-linux/work/ksrc/include/uapi/linux/time.h \
  /home/kasumi/meizu-x8-linux/work/ksrc/include/uapi/linux/time_types.h \
  /home/kasumi/meizu-x8-linux/work/ksrc/include/linux/time32.h \
  /home/kasumi/meizu-x8-linux/work/ksrc/include/linux/timex.h \
  /home/kasumi/meizu-x8-linux/work/ksrc/include/uapi/linux/timex.h \
  /home/kasumi/meizu-x8-linux/work/ksrc/arch/arm64/include/asm/timex.h \
  /home/kasumi/meizu-x8-linux/work/ksrc/arch/arm64/include/asm/arch_timer.h \
    $(wildcard include/config/ARM_ARCH_TIMER_OOL_WORKAROUND) \
  /home/kasumi/meizu-x8-linux/work/ksrc/arch/arm64/include/asm/hwcap.h \
  /home/kasumi/meizu-x8-linux/work/ksrc/arch/arm64/include/uapi/asm/hwcap.h \
  /home/kasumi/meizu-x8-linux/work/ksrc/arch/arm64/include/asm/cpufeature.h \
    $(wildcard include/config/ARM64_SW_TTBR0_PAN) \
    $(wildcard include/config/ARM64_DEBUG_PRIORITY_MASKING) \
    $(wildcard include/config/ARM64_BTI_KERNEL) \
    $(wildcard include/config/ARM64_PA_BITS) \
    $(wildcard include/config/ARM64_HW_AFDBM) \
    $(wildcard include/config/ARM64_AMU_EXTN) \
    $(wildcard include/config/ARM64_LPA2) \
  /home/kasumi/meizu-x8-linux/work/ksrc/include/linux/kernel.h \
    $(wildcard include/config/PREEMPT_VOLUNTARY_BUILD) \
    $(wildcard include/config/PREEMPT_DYNAMIC) \
    $(wildcard include/config/HAVE_PREEMPT_DYNAMIC_CALL) \
    $(wildcard include/config/HAVE_PREEMPT_DYNAMIC_KEY) \
    $(wildcard include/config/PREEMPT_) \
    $(wildcard include/config/DEBUG_ATOMIC_SLEEP) \
    $(wildcard include/config/MMU) \
    $(wildcard include/config/PROVE_LOCKING) \
  /home/kasumi/meizu-x8-linux/work/ksrc/include/linux/align.h \
  /home/kasumi/meizu-x8-linux/work/ksrc/include/vdso/align.h \
  /home/kasumi/meizu-x8-linux/work/ksrc/include/linux/array_size.h \
  /home/kasumi/meizu-x8-linux/work/ksrc/include/linux/kstrtox.h \
  /home/kasumi/meizu-x8-linux/work/ksrc/include/linux/log2.h \
    $(wildcard include/config/ARCH_HAS_ILOG2_U32) \
    $(wildcard include/config/ARCH_HAS_ILOG2_U64) \
  /home/kasumi/meizu-x8-linux/work/ksrc/include/linux/minmax.h \
  /home/kasumi/meizu-x8-linux/work/ksrc/include/linux/sprintf.h \
  /home/kasumi/meizu-x8-linux/work/ksrc/include/linux/static_call_types.h \
    $(wildcard include/config/HAVE_STATIC_CALL) \
  /home/kasumi/meizu-x8-linux/work/ksrc/include/linux/trace_printk.h \
  /home/kasumi/meizu-x8-linux/work/ksrc/include/linux/instruction_pointer.h \
  /home/kasumi/meizu-x8-linux/work/ksrc/include/linux/util_macros.h \
    $(wildcard include/config/FOO_SUSPEND) \
  /home/kasumi/meizu-x8-linux/work/ksrc/include/linux/wordpart.h \
  /home/kasumi/meizu-x8-linux/work/ksrc/include/linux/cpumask.h \
    $(wildcard include/config/FORCE_NR_CPUS) \
    $(wildcard include/config/HOTPLUG_CPU) \
    $(wildcard include/config/DEBUG_PER_CPU_MAPS) \
    $(wildcard include/config/CPUMASK_OFFSTACK) \
  /home/kasumi/meizu-x8-linux/work/ksrc/include/linux/bitmap.h \
  /home/kasumi/meizu-x8-linux/work/ksrc/include/linux/errno.h \
  /home/kasumi/meizu-x8-linux/work/ksrc/include/uapi/linux/errno.h \
  /home/kasumi/meizu-x8-linux/work/ksrc/include/linux/find.h \
  /home/kasumi/meizu-x8-linux/work/ksrc/include/linux/string.h \
    $(wildcard include/config/BINARY_PRINTF) \
  /home/kasumi/meizu-x8-linux/work/ksrc/include/uapi/linux/string.h \
  /home/kasumi/meizu-x8-linux/work/ksrc/arch/arm64/include/asm/string.h \
    $(wildcard include/config/ARCH_HAS_UACCESS_FLUSHCACHE) \
  /home/kasumi/meizu-x8-linux/work/ksrc/include/linux/bitmap-str.h \
  /home/kasumi/meizu-x8-linux/work/ksrc/include/linux/cpumask_types.h \
  /home/kasumi/meizu-x8-linux/work/ksrc/include/linux/threads.h \
    $(wildcard include/config/BASE_SMALL) \
  /home/kasumi/meizu-x8-linux/work/ksrc/include/linux/gfp_types.h \
  /home/kasumi/meizu-x8-linux/work/ksrc/include/linux/numa.h \
    $(wildcard include/config/NUMA_KEEP_MEMINFO) \
    $(wildcard include/config/NUMA) \
    $(wildcard include/config/HAVE_ARCH_NODE_DEV_GROUP) \
  /home/kasumi/meizu-x8-linux/work/ksrc/include/linux/nodemask.h \
    $(wildcard include/config/HIGHMEM) \
  /home/kasumi/meizu-x8-linux/work/ksrc/include/linux/nodemask_types.h \
    $(wildcard include/config/NODES_SHIFT) \
  /home/kasumi/meizu-x8-linux/work/ksrc/include/linux/random.h \
    $(wildcard include/config/VMGENID) \
  /home/kasumi/meizu-x8-linux/work/ksrc/include/uapi/linux/random.h \
  /home/kasumi/meizu-x8-linux/work/ksrc/include/uapi/linux/ioctl.h \
  /home/kasumi/meizu-x8-linux/work/ksrc/arch/arm64/include/generated/uapi/asm/ioctl.h \
  /home/kasumi/meizu-x8-linux/work/ksrc/include/asm-generic/ioctl.h \
  /home/kasumi/meizu-x8-linux/work/ksrc/include/uapi/asm-generic/ioctl.h \
  /home/kasumi/meizu-x8-linux/work/ksrc/include/linux/irqnr.h \
  /home/kasumi/meizu-x8-linux/work/ksrc/include/uapi/linux/irqnr.h \
  /home/kasumi/meizu-x8-linux/work/ksrc/arch/arm64/include/asm/sparsemem.h \
  /home/kasumi/meizu-x8-linux/work/ksrc/arch/arm64/include/asm/pgtable-prot.h \
    $(wildcard include/config/HAVE_ARCH_USERFAULTFD_WP) \
  /home/kasumi/meizu-x8-linux/work/ksrc/arch/arm64/include/asm/memory.h \
    $(wildcard include/config/ARM64_VA_BITS) \
    $(wildcard include/config/KASAN_SHADOW_OFFSET) \
    $(wildcard include/config/RANDOMIZE_BASE) \
    $(wildcard include/config/DEBUG_VIRTUAL) \
    $(wildcard include/config/EFI) \
    $(wildcard include/config/ARM_GIC_V3_ITS) \
  /home/kasumi/meizu-x8-linux/work/ksrc/include/linux/sizes.h \
  /home/kasumi/meizu-x8-linux/work/ksrc/arch/arm64/include/asm/page-def.h \
  /home/kasumi/meizu-x8-linux/work/ksrc/include/vdso/page.h \
    $(wildcard include/config/PAGE_SHIFT) \
  /home/kasumi/meizu-x8-linux/work/ksrc/include/linux/mmdebug.h \
    $(wildcard include/config/DEBUG_VM) \
    $(wildcard include/config/DEBUG_VM_IRQSOFF) \
    $(wildcard include/config/DEBUG_VM_PGFLAGS) \
  /home/kasumi/meizu-x8-linux/work/ksrc/arch/arm64/include/asm/boot.h \
  /home/kasumi/meizu-x8-linux/work/ksrc/arch/arm64/include/asm/sections.h \
  /home/kasumi/meizu-x8-linux/work/ksrc/include/asm-generic/sections.h \
    $(wildcard include/config/HAVE_FUNCTION_DESCRIPTORS) \
  /home/kasumi/meizu-x8-linux/work/ksrc/include/asm-generic/memory_model.h \
    $(wildcard include/config/FLATMEM) \
    $(wildcard include/config/SPARSEMEM_VMEMMAP) \
    $(wildcard include/config/SPARSEMEM) \
  /home/kasumi/meizu-x8-linux/work/ksrc/include/linux/pfn.h \
  /home/kasumi/meizu-x8-linux/work/ksrc/arch/arm64/include/asm/pgtable-hwdef.h \
    $(wildcard include/config/PGTABLE_LEVELS) \
    $(wildcard include/config/ARM64_CONT_PTE_SHIFT) \
    $(wildcard include/config/ARM64_CONT_PMD_SHIFT) \
    $(wildcard include/config/ARM64_VA_BITS_52) \
  /home/kasumi/meizu-x8-linux/work/ksrc/arch/arm64/include/asm/pgtable-types.h \
  /home/kasumi/meizu-x8-linux/work/ksrc/include/asm-generic/pgtable-nop4d.h \
  /home/kasumi/meizu-x8-linux/work/ksrc/arch/arm64/include/asm/rsi.h \
  /home/kasumi/meizu-x8-linux/work/ksrc/arch/arm64/include/asm/rsi_cmds.h \
  /home/kasumi/meizu-x8-linux/work/ksrc/include/linux/arm-smccc.h \
    $(wildcard include/config/HAVE_ARM_SMCCC) \
    $(wildcard include/config/ARM) \
  /home/kasumi/meizu-x8-linux/work/ksrc/include/linux/uuid.h \
  /home/kasumi/meizu-x8-linux/work/ksrc/arch/arm64/include/asm/rsi_smc.h \
  /home/kasumi/meizu-x8-linux/work/ksrc/arch/arm64/include/generated/asm/kernel-hwcap.h \
  /home/kasumi/meizu-x8-linux/work/ksrc/include/linux/percpu.h \
    $(wildcard include/config/RANDOM_KMALLOC_CACHES) \
    $(wildcard include/config/PAGE_SIZE_4KB) \
    $(wildcard include/config/NEED_PER_CPU_PAGE_FIRST_CHUNK) \
    $(wildcard include/config/HAVE_SETUP_PER_CPU_AREA) \
  /home/kasumi/meizu-x8-linux/work/ksrc/include/linux/alloc_tag.h \
    $(wildcard include/config/MEM_ALLOC_PROFILING_DEBUG) \
    $(wildcard include/config/MEM_ALLOC_PROFILING) \
    $(wildcard include/config/ARCH_MODULE_NEEDS_WEAK_PER_CPU) \
    $(wildcard include/config/MEM_ALLOC_PROFILING_ENABLED_BY_DEFAULT) \
  /home/kasumi/meizu-x8-linux/work/ksrc/include/linux/codetag.h \
    $(wildcard include/config/CODE_TAGGING) \
  /home/kasumi/meizu-x8-linux/work/ksrc/include/linux/preempt.h \
    $(wildcard include/config/PREEMPT_RT) \
    $(wildcard include/config/PREEMPT_COUNT) \
    $(wildcard include/config/DEBUG_PREEMPT) \
    $(wildcard include/config/TRACE_PREEMPT_TOGGLE) \
    $(wildcard include/config/PREEMPTION) \
    $(wildcard include/config/PREEMPT_NOTIFIERS) \
    $(wildcard include/config/PREEMPT_NONE) \
    $(wildcard include/config/PREEMPT_VOLUNTARY) \
    $(wildcard include/config/PREEMPT) \
    $(wildcard include/config/PREEMPT_LAZY) \
  /home/kasumi/meizu-x8-linux/work/ksrc/arch/arm64/include/asm/preempt.h \
  /home/kasumi/meizu-x8-linux/work/ksrc/include/linux/thread_info.h \
    $(wildcard include/config/THREAD_INFO_IN_TASK) \
    $(wildcard include/config/GENERIC_ENTRY) \
    $(wildcard include/config/ARCH_HAS_PREEMPT_LAZY) \
    $(wildcard include/config/HAVE_ARCH_WITHIN_STACK_FRAMES) \
    $(wildcard include/config/SH) \
  /home/kasumi/meizu-x8-linux/work/ksrc/include/linux/restart_block.h \
  /home/kasumi/meizu-x8-linux/work/ksrc/arch/arm64/include/asm/current.h \
  /home/kasumi/meizu-x8-linux/work/ksrc/arch/arm64/include/asm/thread_info.h \
    $(wildcard include/config/SHADOW_CALL_STACK) \
    $(wildcard include/config/ARM64_MPAM) \
  /home/kasumi/meizu-x8-linux/work/ksrc/arch/arm64/include/asm/stack_pointer.h \
  /home/kasumi/meizu-x8-linux/work/ksrc/arch/arm64/include/asm/percpu.h \
  /home/kasumi/meizu-x8-linux/work/ksrc/include/asm-generic/percpu.h \
  /home/kasumi/meizu-x8-linux/work/ksrc/include/linux/percpu-defs.h \
    $(wildcard include/config/DEBUG_FORCE_WEAK_PER_CPU) \
    $(wildcard include/config/AMD_MEM_ENCRYPT) \
  /home/kasumi/meizu-x8-linux/work/ksrc/include/linux/smp.h \
    $(wildcard include/config/UP_LATE_INIT) \
    $(wildcard include/config/CSD_LOCK_WAIT_DEBUG) \
  /home/kasumi/meizu-x8-linux/work/ksrc/include/linux/smp_types.h \
  /home/kasumi/meizu-x8-linux/work/ksrc/include/linux/llist.h \
    $(wildcard include/config/ARCH_HAVE_NMI_SAFE_CMPXCHG) \
  /home/kasumi/meizu-x8-linux/work/ksrc/arch/arm64/include/asm/smp.h \
    $(wildcard include/config/ARM64_ACPI_PARKING_PROTOCOL) \
  /home/kasumi/meizu-x8-linux/work/ksrc/include/linux/irqflags.h \
    $(wildcard include/config/TRACE_IRQFLAGS) \
    $(wildcard include/config/IRQSOFF_TRACER) \
    $(wildcard include/config/PREEMPT_TRACER) \
    $(wildcard include/config/DEBUG_IRQFLAGS) \
    $(wildcard include/config/TRACE_IRQFLAGS_SUPPORT) \
  /home/kasumi/meizu-x8-linux/work/ksrc/include/linux/irqflags_types.h \
  /home/kasumi/meizu-x8-linux/work/ksrc/arch/arm64/include/asm/irqflags.h \
  /home/kasumi/meizu-x8-linux/work/ksrc/arch/arm64/include/asm/ptrace.h \
  /home/kasumi/meizu-x8-linux/work/ksrc/arch/arm64/include/uapi/asm/ptrace.h \
  /home/kasumi/meizu-x8-linux/work/ksrc/arch/arm64/include/uapi/asm/sve_context.h \
  /home/kasumi/meizu-x8-linux/work/ksrc/include/linux/irqchip/arm-gic-v3-prio.h \
  /home/kasumi/meizu-x8-linux/work/ksrc/arch/arm64/include/asm/stacktrace/frame.h \
  /home/kasumi/meizu-x8-linux/work/ksrc/include/linux/sched.h \
    $(wildcard include/config/VIRT_CPU_ACCOUNTING_NATIVE) \
    $(wildcard include/config/SCHED_INFO) \
    $(wildcard include/config/SCHEDSTATS) \
    $(wildcard include/config/SCHED_CORE) \
    $(wildcard include/config/FAIR_GROUP_SCHED) \
    $(wildcard include/config/RT_GROUP_SCHED) \
    $(wildcard include/config/RT_MUTEXES) \
    $(wildcard include/config/UCLAMP_TASK) \
    $(wildcard include/config/UCLAMP_BUCKETS_COUNT) \
    $(wildcard include/config/KMAP_LOCAL) \
    $(wildcard include/config/SCHED_CLASS_EXT) \
    $(wildcard include/config/CGROUP_SCHED) \
    $(wildcard include/config/CFS_BANDWIDTH) \
    $(wildcard include/config/BLK_DEV_IO_TRACE) \
    $(wildcard include/config/PREEMPT_RCU) \
    $(wildcard include/config/TASKS_RCU) \
    $(wildcard include/config/TASKS_TRACE_RCU) \
    $(wildcard include/config/TRIVIAL_PREEMPT_RCU) \
    $(wildcard include/config/MEMCG_V1) \
    $(wildcard include/config/LRU_GEN) \
    $(wildcard include/config/COMPAT_BRK) \
    $(wildcard include/config/CGROUPS) \
    $(wildcard include/config/BLK_CGROUP) \
    $(wildcard include/config/PSI) \
    $(wildcard include/config/PAGE_OWNER) \
    $(wildcard include/config/EVENTFD) \
    $(wildcard include/config/ARCH_HAS_CPU_PASID) \
    $(wildcard include/config/X86_BUS_LOCK_DETECT) \
    $(wildcard include/config/TASK_DELAY_ACCT) \
    $(wildcard include/config/STACKPROTECTOR) \
    $(wildcard include/config/ARCH_HAS_SCALED_CPUTIME) \
    $(wildcard include/config/VIRT_CPU_ACCOUNTING_GEN) \
    $(wildcard include/config/NO_HZ_FULL) \
    $(wildcard include/config/POSIX_CPUTIMERS) \
    $(wildcard include/config/POSIX_CPU_TIMERS_TASK_WORK) \
    $(wildcard include/config/KEYS) \
    $(wildcard include/config/SYSVIPC) \
    $(wildcard include/config/DETECT_HUNG_TASK) \
    $(wildcard include/config/IO_URING) \
    $(wildcard include/config/AUDIT) \
    $(wildcard include/config/AUDITSYSCALL) \
    $(wildcard include/config/DETECT_HUNG_TASK_BLOCKER) \
    $(wildcard include/config/UBSAN) \
    $(wildcard include/config/UBSAN_TRAP) \
    $(wildcard include/config/COMPACTION) \
    $(wildcard include/config/TASK_XACCT) \
    $(wildcard include/config/CPUSETS) \
    $(wildcard include/config/X86_CPU_RESCTRL) \
    $(wildcard include/config/FUTEX) \
    $(wildcard include/config/PERF_EVENTS) \
    $(wildcard include/config/NUMA_BALANCING) \
    $(wildcard include/config/ARCH_HAS_LAZY_MMU_MODE) \
    $(wildcard include/config/FAULT_INJECTION) \
    $(wildcard include/config/LATENCYTOP) \
    $(wildcard include/config/FUNCTION_GRAPH_TRACER) \
    $(wildcard include/config/KCOV) \
    $(wildcard include/config/MEMCG) \
    $(wildcard include/config/UPROBES) \
    $(wildcard include/config/BCACHE) \
    $(wildcard include/config/VMAP_STACK) \
    $(wildcard include/config/SECURITY) \
    $(wildcard include/config/BPF_SYSCALL) \
    $(wildcard include/config/KSTACK_ERASE) \
    $(wildcard include/config/KSTACK_ERASE_METRICS) \
    $(wildcard include/config/X86_MCE) \
    $(wildcard include/config/KRETPROBES) \
    $(wildcard include/config/RETHOOK) \
    $(wildcard include/config/ARCH_HAS_PARANOID_L1D_FLUSH) \
    $(wildcard include/config/RV) \
    $(wildcard include/config/RV_PER_TASK_MONITORS) \
    $(wildcard include/config/USER_EVENTS) \
    $(wildcard include/config/UNWIND_USER) \
    $(wildcard include/config/SCHED_PROXY_EXEC) \
    $(wildcard include/config/SCHED_MM_CID) \
  /home/kasumi/meizu-x8-linux/work/ksrc/include/uapi/linux/sched.h \
  /home/kasumi/meizu-x8-linux/work/ksrc/arch/arm64/include/asm/processor.h \
    $(wildcard include/config/KUSER_HELPERS) \
    $(wildcard include/config/ARM64_FORCE_52BIT) \
    $(wildcard include/config/HAVE_HW_BREAKPOINT) \
    $(wildcard include/config/ARM64_TAGGED_ADDR_ABI) \
  /home/kasumi/meizu-x8-linux/work/ksrc/include/vdso/processor.h \
  /home/kasumi/meizu-x8-linux/work/ksrc/arch/arm64/include/asm/vdso/processor.h \
  /home/kasumi/meizu-x8-linux/work/ksrc/arch/arm64/include/asm/hw_breakpoint.h \
    $(wildcard include/config/CPU_PM) \
  /home/kasumi/meizu-x8-linux/work/ksrc/arch/arm64/include/asm/virt.h \
    $(wildcard include/config/KVM) \
  /home/kasumi/meizu-x8-linux/work/ksrc/arch/arm64/include/asm/kasan.h \
  /home/kasumi/meizu-x8-linux/work/ksrc/arch/arm64/include/asm/mte-kasan.h \
  /home/kasumi/meizu-x8-linux/work/ksrc/arch/arm64/include/asm/pointer_auth.h \
  /home/kasumi/meizu-x8-linux/work/ksrc/include/uapi/linux/prctl.h \
  /home/kasumi/meizu-x8-linux/work/ksrc/arch/arm64/include/asm/spectre.h \
  /home/kasumi/meizu-x8-linux/work/ksrc/arch/arm64/include/asm/fpsimd.h \
  /home/kasumi/meizu-x8-linux/work/ksrc/arch/arm64/include/uapi/asm/sigcontext.h \
  /home/kasumi/meizu-x8-linux/work/ksrc/include/linux/pid_types.h \
  /home/kasumi/meizu-x8-linux/work/ksrc/include/linux/sem_types.h \
  /home/kasumi/meizu-x8-linux/work/ksrc/include/linux/shm.h \
  /home/kasumi/meizu-x8-linux/work/ksrc/arch/arm64/include/asm/page.h \
  /home/kasumi/meizu-x8-linux/work/ksrc/include/linux/personality.h \
  /home/kasumi/meizu-x8-linux/work/ksrc/include/uapi/linux/personality.h \
  /home/kasumi/meizu-x8-linux/work/ksrc/include/asm-generic/getorder.h \
  /home/kasumi/meizu-x8-linux/work/ksrc/arch/arm64/include/asm/shmparam.h \
  /home/kasumi/meizu-x8-linux/work/ksrc/include/asm-generic/shmparam.h \
  /home/kasumi/meizu-x8-linux/work/ksrc/include/linux/kmsan_types.h \
  /home/kasumi/meizu-x8-linux/work/ksrc/include/linux/mutex_types.h \
    $(wildcard include/config/MUTEX_SPIN_ON_OWNER) \
    $(wildcard include/config/DEBUG_MUTEXES) \
  /home/kasumi/meizu-x8-linux/work/ksrc/include/linux/osq_lock.h \
  /home/kasumi/meizu-x8-linux/work/ksrc/include/linux/spinlock_types.h \
  /home/kasumi/meizu-x8-linux/work/ksrc/include/linux/rwlock_types.h \
  /home/kasumi/meizu-x8-linux/work/ksrc/include/linux/plist_types.h \
  /home/kasumi/meizu-x8-linux/work/ksrc/include/linux/hrtimer_types.h \
  /home/kasumi/meizu-x8-linux/work/ksrc/include/linux/timerqueue_types.h \
  /home/kasumi/meizu-x8-linux/work/ksrc/include/linux/rbtree_types.h \
  /home/kasumi/meizu-x8-linux/work/ksrc/include/linux/timer_types.h \
  /home/kasumi/meizu-x8-linux/work/ksrc/include/linux/seccomp_types.h \
    $(wildcard include/config/SECCOMP) \
  /home/kasumi/meizu-x8-linux/work/ksrc/include/linux/refcount_types.h \
  /home/kasumi/meizu-x8-linux/work/ksrc/include/linux/resource.h \
  /home/kasumi/meizu-x8-linux/work/ksrc/include/uapi/linux/resource.h \
  /home/kasumi/meizu-x8-linux/work/ksrc/arch/arm64/include/generated/uapi/asm/resource.h \
  /home/kasumi/meizu-x8-linux/work/ksrc/include/asm-generic/resource.h \
  /home/kasumi/meizu-x8-linux/work/ksrc/include/uapi/asm-generic/resource.h \
  /home/kasumi/meizu-x8-linux/work/ksrc/include/linux/latencytop.h \
  /home/kasumi/meizu-x8-linux/work/ksrc/include/linux/sched/prio.h \
  /home/kasumi/meizu-x8-linux/work/ksrc/include/linux/sched/types.h \
  /home/kasumi/meizu-x8-linux/work/ksrc/include/linux/signal_types.h \
    $(wildcard include/config/OLD_SIGACTION) \
  /home/kasumi/meizu-x8-linux/work/ksrc/include/uapi/linux/signal.h \
  /home/kasumi/meizu-x8-linux/work/ksrc/arch/arm64/include/asm/signal.h \
  /home/kasumi/meizu-x8-linux/work/ksrc/arch/arm64/include/uapi/asm/signal.h \
  /home/kasumi/meizu-x8-linux/work/ksrc/include/asm-generic/signal.h \
  /home/kasumi/meizu-x8-linux/work/ksrc/include/uapi/asm-generic/signal.h \
  /home/kasumi/meizu-x8-linux/work/ksrc/include/uapi/asm-generic/signal-defs.h \
  /home/kasumi/meizu-x8-linux/work/ksrc/arch/arm64/include/generated/uapi/asm/siginfo.h \
  /home/kasumi/meizu-x8-linux/work/ksrc/include/uapi/asm-generic/siginfo.h \
  /home/kasumi/meizu-x8-linux/work/ksrc/include/linux/spinlock.h \
  /home/kasumi/meizu-x8-linux/work/ksrc/include/linux/bottom_half.h \
  /home/kasumi/meizu-x8-linux/work/ksrc/include/linux/lockdep.h \
    $(wildcard include/config/DEBUG_LOCKING_API_SELFTESTS) \
  /home/kasumi/meizu-x8-linux/work/ksrc/arch/arm64/include/generated/asm/mmiowb.h \
  /home/kasumi/meizu-x8-linux/work/ksrc/include/asm-generic/mmiowb.h \
    $(wildcard include/config/MMIOWB) \
  /home/kasumi/meizu-x8-linux/work/ksrc/arch/arm64/include/asm/spinlock.h \
  /home/kasumi/meizu-x8-linux/work/ksrc/arch/arm64/include/generated/asm/qspinlock.h \
  /home/kasumi/meizu-x8-linux/work/ksrc/include/asm-generic/qspinlock.h \
  /home/kasumi/meizu-x8-linux/work/ksrc/arch/arm64/include/generated/asm/qrwlock.h \
  /home/kasumi/meizu-x8-linux/work/ksrc/include/asm-generic/qrwlock.h \
  /home/kasumi/meizu-x8-linux/work/ksrc/include/linux/rwlock.h \
  /home/kasumi/meizu-x8-linux/work/ksrc/include/linux/spinlock_api_smp.h \
    $(wildcard include/config/INLINE_SPIN_LOCK) \
    $(wildcard include/config/INLINE_SPIN_LOCK_BH) \
    $(wildcard include/config/INLINE_SPIN_LOCK_IRQ) \
    $(wildcard include/config/INLINE_SPIN_LOCK_IRQSAVE) \
    $(wildcard include/config/INLINE_SPIN_TRYLOCK) \
    $(wildcard include/config/INLINE_SPIN_TRYLOCK_BH) \
    $(wildcard include/config/UNINLINE_SPIN_UNLOCK) \
    $(wildcard include/config/INLINE_SPIN_UNLOCK_BH) \
    $(wildcard include/config/INLINE_SPIN_UNLOCK_IRQ) \
    $(wildcard include/config/INLINE_SPIN_UNLOCK_IRQRESTORE) \
    $(wildcard include/config/GENERIC_LOCKBREAK) \
  /home/kasumi/meizu-x8-linux/work/ksrc/include/linux/rwlock_api_smp.h \
    $(wildcard include/config/INLINE_READ_LOCK) \
    $(wildcard include/config/INLINE_WRITE_LOCK) \
    $(wildcard include/config/INLINE_READ_LOCK_BH) \
    $(wildcard include/config/INLINE_WRITE_LOCK_BH) \
    $(wildcard include/config/INLINE_READ_LOCK_IRQ) \
    $(wildcard include/config/INLINE_WRITE_LOCK_IRQ) \
    $(wildcard include/config/INLINE_READ_LOCK_IRQSAVE) \
    $(wildcard include/config/INLINE_WRITE_LOCK_IRQSAVE) \
    $(wildcard include/config/INLINE_READ_TRYLOCK) \
    $(wildcard include/config/INLINE_WRITE_TRYLOCK) \
    $(wildcard include/config/INLINE_READ_UNLOCK) \
    $(wildcard include/config/INLINE_WRITE_UNLOCK) \
    $(wildcard include/config/INLINE_READ_UNLOCK_BH) \
    $(wildcard include/config/INLINE_WRITE_UNLOCK_BH) \
    $(wildcard include/config/INLINE_READ_UNLOCK_IRQ) \
    $(wildcard include/config/INLINE_WRITE_UNLOCK_IRQ) \
    $(wildcard include/config/INLINE_READ_UNLOCK_IRQRESTORE) \
    $(wildcard include/config/INLINE_WRITE_UNLOCK_IRQRESTORE) \
  /home/kasumi/meizu-x8-linux/work/ksrc/include/linux/syscall_user_dispatch_types.h \
  /home/kasumi/meizu-x8-linux/work/ksrc/include/linux/mm_types_task.h \
    $(wildcard include/config/ARCH_WANT_BATCHED_UNMAP_TLB_FLUSH) \
  /home/kasumi/meizu-x8-linux/work/ksrc/arch/arm64/include/asm/tlbbatch.h \
  /home/kasumi/meizu-x8-linux/work/ksrc/include/linux/netdevice_xmit.h \
    $(wildcard include/config/NET_ACT_MIRRED) \
    $(wildcard include/config/NET_EGRESS) \
    $(wildcard include/config/NF_DUP_NETDEV) \
  /home/kasumi/meizu-x8-linux/work/ksrc/include/linux/task_io_accounting.h \
    $(wildcard include/config/TASK_IO_ACCOUNTING) \
  /home/kasumi/meizu-x8-linux/work/ksrc/include/linux/posix-timers_types.h \
  /home/kasumi/meizu-x8-linux/work/ksrc/include/linux/rseq_types.h \
    $(wildcard include/config/RSEQ) \
    $(wildcard include/config/RSEQ_SLICE_EXTENSION) \
  /home/kasumi/meizu-x8-linux/work/ksrc/include/linux/irq_work_types.h \
  /home/kasumi/meizu-x8-linux/work/ksrc/include/linux/workqueue_types.h \
  /home/kasumi/meizu-x8-linux/work/ksrc/include/linux/seqlock_types.h \
  /home/kasumi/meizu-x8-linux/work/ksrc/include/linux/kcsan.h \
  /home/kasumi/meizu-x8-linux/work/ksrc/include/linux/rv.h \
    $(wildcard include/config/RV_LTL_MONITOR) \
    $(wildcard include/config/RV_HA_MONITOR) \
    $(wildcard include/config/RV_REACTORS) \
  /home/kasumi/meizu-x8-linux/work/ksrc/include/linux/uidgid_types.h \
  /home/kasumi/meizu-x8-linux/work/ksrc/include/linux/tracepoint-defs.h \
  /home/kasumi/meizu-x8-linux/work/ksrc/include/linux/unwind_deferred_types.h \
  /home/kasumi/meizu-x8-linux/work/ksrc/arch/arm64/include/generated/asm/kmap_size.h \
  /home/kasumi/meizu-x8-linux/work/ksrc/include/asm-generic/kmap_size.h \
    $(wildcard include/config/DEBUG_KMAP_LOCAL) \
  /home/kasumi/meizu-x8-linux/work/ksrc/include/generated/rq-offsets.h \
  /home/kasumi/meizu-x8-linux/work/ksrc/include/linux/sched/ext.h \
    $(wildcard include/config/EXT_GROUP_SCHED) \
  /home/kasumi/meizu-x8-linux/work/ksrc/include/clocksource/arm_arch_timer.h \
    $(wildcard include/config/ARM_ARCH_TIMER) \
  /home/kasumi/meizu-x8-linux/work/ksrc/include/linux/timecounter.h \
  /home/kasumi/meizu-x8-linux/work/ksrc/include/asm-generic/timex.h \
  /home/kasumi/meizu-x8-linux/work/ksrc/include/vdso/time32.h \
  /home/kasumi/meizu-x8-linux/work/ksrc/include/vdso/time.h \
  /home/kasumi/meizu-x8-linux/work/ksrc/arch/arm64/include/asm/compat.h \
  /home/kasumi/meizu-x8-linux/work/ksrc/include/asm-generic/compat.h \
    $(wildcard include/config/COMPAT_FOR_U64_ALIGNMENT) \
  /home/kasumi/meizu-x8-linux/work/ksrc/include/linux/sched/task_stack.h \
    $(wildcard include/config/STACK_GROWSUP) \
    $(wildcard include/config/DEBUG_STACK_USAGE) \
  /home/kasumi/meizu-x8-linux/work/ksrc/include/uapi/linux/magic.h \
  /home/kasumi/meizu-x8-linux/work/ksrc/include/linux/refcount.h \
  /home/kasumi/meizu-x8-linux/work/ksrc/include/linux/kasan.h \
    $(wildcard include/config/KASAN_STACK) \
    $(wildcard include/config/KASAN_VMALLOC) \
  /home/kasumi/meizu-x8-linux/work/ksrc/include/uapi/linux/stat.h \
  /home/kasumi/meizu-x8-linux/work/ksrc/include/linux/uidgid.h \
    $(wildcard include/config/MULTIUSER) \
    $(wildcard include/config/USER_NS) \
  /home/kasumi/meizu-x8-linux/work/ksrc/include/linux/highuid.h \
  /home/kasumi/meizu-x8-linux/work/ksrc/include/linux/buildid.h \
    $(wildcard include/config/VMCORE_INFO) \
  /home/kasumi/meizu-x8-linux/work/ksrc/include/linux/kmod.h \
  /home/kasumi/meizu-x8-linux/work/ksrc/include/linux/umh.h \
  /home/kasumi/meizu-x8-linux/work/ksrc/include/linux/gfp.h \
    $(wildcard include/config/ZONE_DMA) \
    $(wildcard include/config/ZONE_DMA32) \
    $(wildcard include/config/ZONE_DEVICE) \
    $(wildcard include/config/CONTIG_ALLOC) \
  /home/kasumi/meizu-x8-linux/work/ksrc/include/linux/mmzone.h \
    $(wildcard include/config/ARCH_FORCE_MAX_ORDER) \
    $(wildcard include/config/PAGE_BLOCK_MAX_ORDER) \
    $(wildcard include/config/HAVE_GIGANTIC_FOLIOS) \
    $(wildcard include/config/HUGETLB_PAGE) \
    $(wildcard include/config/HUGETLB_PAGE_OPTIMIZE_VMEMMAP) \
    $(wildcard include/config/CMA) \
    $(wildcard include/config/MEMORY_ISOLATION) \
    $(wildcard include/config/ZSMALLOC) \
    $(wildcard include/config/UNACCEPTED_MEMORY) \
    $(wildcard include/config/IOMMU_SUPPORT) \
    $(wildcard include/config/SWAP) \
    $(wildcard include/config/TRANSPARENT_HUGEPAGE) \
    $(wildcard include/config/LRU_GEN_STATS) \
    $(wildcard include/config/LRU_GEN_WALKS_MMU) \
    $(wildcard include/config/MEMORY_FAILURE) \
    $(wildcard include/config/PAGE_EXTENSION) \
    $(wildcard include/config/DEFERRED_STRUCT_PAGE_INIT) \
    $(wildcard include/config/HAVE_MEMORYLESS_NODES) \
    $(wildcard include/config/SPARSEMEM_EXTREME) \
    $(wildcard include/config/SPARSEMEM_VMEMMAP_PREINIT) \
    $(wildcard include/config/HAVE_ARCH_PFN_VALID) \
  /home/kasumi/meizu-x8-linux/work/ksrc/include/linux/list_nulls.h \
  /home/kasumi/meizu-x8-linux/work/ksrc/include/linux/wait.h \
  /home/kasumi/meizu-x8-linux/work/ksrc/include/linux/seqlock.h \
    $(wildcard include/config/CC_IS_GCC) \
    $(wildcard include/config/GCC_VERSION) \
  /home/kasumi/meizu-x8-linux/work/ksrc/include/linux/mutex.h \
  /home/kasumi/meizu-x8-linux/work/ksrc/include/linux/debug_locks.h \
  /home/kasumi/meizu-x8-linux/work/ksrc/include/linux/pageblock-flags.h \
    $(wildcard include/config/HUGETLB_PAGE_SIZE_VARIABLE) \
  /home/kasumi/meizu-x8-linux/work/ksrc/include/linux/page-flags-layout.h \
  /home/kasumi/meizu-x8-linux/work/ksrc/include/generated/bounds.h \
  /home/kasumi/meizu-x8-linux/work/ksrc/include/linux/mm_types.h \
    $(wildcard include/config/HAVE_ALIGNED_STRUCT_PAGE) \
    $(wildcard include/config/SLAB_OBJ_EXT) \
    $(wildcard include/config/HUGETLB_PMD_PAGE_TABLE_SHARING) \
    $(wildcard include/config/SLAB_FREELIST_HARDENED) \
    $(wildcard include/config/USERFAULTFD) \
    $(wildcard include/config/ANON_VMA_NAME) \
    $(wildcard include/config/PER_VMA_LOCK) \
    $(wildcard include/config/HAVE_ARCH_COMPAT_MMAP_BASES) \
    $(wildcard include/config/MEMBARRIER) \
    $(wildcard include/config/FUTEX_PRIVATE_HASH) \
    $(wildcard include/config/ARCH_HAS_ELF_CORE_EFLAGS) \
    $(wildcard include/config/AIO) \
    $(wildcard include/config/MMU_NOTIFIER) \
    $(wildcard include/config/SPLIT_PMD_PTLOCKS) \
    $(wildcard include/config/IOMMU_MM_DATA) \
    $(wildcard include/config/KSM) \
    $(wildcard include/config/MM_ID) \
    $(wildcard include/config/CORE_DUMP_DEFAULT_ELF_HEADERS) \
  /home/kasumi/meizu-x8-linux/work/ksrc/include/linux/auxvec.h \
  /home/kasumi/meizu-x8-linux/work/ksrc/include/uapi/linux/auxvec.h \
  /home/kasumi/meizu-x8-linux/work/ksrc/arch/arm64/include/uapi/asm/auxvec.h \
  /home/kasumi/meizu-x8-linux/work/ksrc/include/linux/kref.h \
  /home/kasumi/meizu-x8-linux/work/ksrc/include/linux/rbtree.h \
  /home/kasumi/meizu-x8-linux/work/ksrc/include/linux/rcupdate.h \
    $(wildcard include/config/TINY_RCU) \
    $(wildcard include/config/RCU_STRICT_GRACE_PERIOD) \
    $(wildcard include/config/RCU_LAZY) \
    $(wildcard include/config/RCU_STALL_COMMON) \
    $(wildcard include/config/VIRT_XFER_TO_GUEST_WORK) \
    $(wildcard include/config/RCU_NOCB_CPU) \
    $(wildcard include/config/TASKS_RCU_GENERIC) \
    $(wildcard include/config/TASKS_RUDE_RCU) \
    $(wildcard include/config/TREE_RCU) \
    $(wildcard include/config/DEBUG_OBJECTS_RCU_HEAD) \
    $(wildcard include/config/PROVE_RCU) \
    $(wildcard include/config/ARCH_WEAK_RELEASE_ACQUIRE) \
  /home/kasumi/meizu-x8-linux/work/ksrc/include/linux/context_tracking_irq.h \
    $(wildcard include/config/CONTEXT_TRACKING_IDLE) \
  /home/kasumi/meizu-x8-linux/work/ksrc/include/linux/rcutree.h \
  /home/kasumi/meizu-x8-linux/work/ksrc/include/linux/maple_tree.h \
    $(wildcard include/config/MAPLE_RCU_DISABLED) \
    $(wildcard include/config/DEBUG_MAPLE_TREE) \
  /home/kasumi/meizu-x8-linux/work/ksrc/include/linux/rwsem.h \
    $(wildcard include/config/RWSEM_SPIN_ON_OWNER) \
    $(wildcard include/config/DEBUG_RWSEMS) \
  /home/kasumi/meizu-x8-linux/work/ksrc/include/linux/completion.h \
  /home/kasumi/meizu-x8-linux/work/ksrc/include/linux/swait.h \
  /home/kasumi/meizu-x8-linux/work/ksrc/include/linux/uprobes.h \
  /home/kasumi/meizu-x8-linux/work/ksrc/include/linux/timer.h \
    $(wildcard include/config/DEBUG_OBJECTS_TIMERS) \
    $(wildcard include/config/NO_HZ_COMMON) \
  /home/kasumi/meizu-x8-linux/work/ksrc/include/linux/ktime.h \
  /home/kasumi/meizu-x8-linux/work/ksrc/include/linux/jiffies.h \
  /home/kasumi/meizu-x8-linux/work/ksrc/include/vdso/jiffies.h \
  /home/kasumi/meizu-x8-linux/work/ksrc/include/generated/timeconst.h \
  /home/kasumi/meizu-x8-linux/work/ksrc/include/vdso/ktime.h \
  /home/kasumi/meizu-x8-linux/work/ksrc/include/linux/timekeeping.h \
    $(wildcard include/config/POSIX_AUX_CLOCKS) \
    $(wildcard include/config/GENERIC_CMOS_UPDATE) \
  /home/kasumi/meizu-x8-linux/work/ksrc/include/linux/clocksource_ids.h \
  /home/kasumi/meizu-x8-linux/work/ksrc/include/linux/debugobjects.h \
    $(wildcard include/config/DEBUG_OBJECTS) \
    $(wildcard include/config/DEBUG_OBJECTS_FREE) \
  /home/kasumi/meizu-x8-linux/work/ksrc/arch/arm64/include/asm/uprobes.h \
  /home/kasumi/meizu-x8-linux/work/ksrc/arch/arm64/include/asm/debug-monitors.h \
  /home/kasumi/meizu-x8-linux/work/ksrc/arch/arm64/include/asm/esr.h \
  /home/kasumi/meizu-x8-linux/work/ksrc/arch/arm64/include/asm/probes.h \
  /home/kasumi/meizu-x8-linux/work/ksrc/include/linux/workqueue.h \
    $(wildcard include/config/DEBUG_OBJECTS_WORK) \
    $(wildcard include/config/FREEZER) \
    $(wildcard include/config/WQ_WATCHDOG) \
  /home/kasumi/meizu-x8-linux/work/ksrc/include/linux/percpu_counter.h \
  /home/kasumi/meizu-x8-linux/work/ksrc/arch/arm64/include/asm/mmu.h \
    $(wildcard include/config/ARM64_E0PD) \
  /home/kasumi/meizu-x8-linux/work/ksrc/include/linux/page-flags.h \
    $(wildcard include/config/PAGE_IDLE_FLAG) \
    $(wildcard include/config/ARCH_USES_PG_ARCH_2) \
    $(wildcard include/config/ARCH_USES_PG_ARCH_3) \
    $(wildcard include/config/MIGRATION) \
    $(wildcard include/config/DEBUG_KMAP_LOCAL_FORCE_MAP) \
  /home/kasumi/meizu-x8-linux/work/ksrc/include/linux/local_lock.h \
  /home/kasumi/meizu-x8-linux/work/ksrc/include/linux/local_lock_internal.h \
  /home/kasumi/meizu-x8-linux/work/ksrc/include/linux/zswap.h \
    $(wildcard include/config/ZSWAP) \
  /home/kasumi/meizu-x8-linux/work/ksrc/include/linux/memory_hotplug.h \
    $(wildcard include/config/ARCH_HAS_ADD_PAGES) \
    $(wildcard include/config/MEMORY_HOTREMOVE) \
  /home/kasumi/meizu-x8-linux/work/ksrc/include/linux/notifier.h \
  /home/kasumi/meizu-x8-linux/work/ksrc/include/linux/srcu.h \
    $(wildcard include/config/TINY_SRCU) \
    $(wildcard include/config/NEED_SRCU_NMI_SAFE) \
  /home/kasumi/meizu-x8-linux/work/ksrc/include/linux/rcu_segcblist.h \
  /home/kasumi/meizu-x8-linux/work/ksrc/include/linux/srcutree.h \
  /home/kasumi/meizu-x8-linux/work/ksrc/include/linux/rcu_node_tree.h \
    $(wildcard include/config/RCU_FANOUT) \
    $(wildcard include/config/RCU_FANOUT_LEAF) \
  /home/kasumi/meizu-x8-linux/work/ksrc/arch/arm64/include/generated/asm/mmzone.h \
  /home/kasumi/meizu-x8-linux/work/ksrc/include/asm-generic/mmzone.h \
  /home/kasumi/meizu-x8-linux/work/ksrc/include/linux/topology.h \
    $(wildcard include/config/USE_PERCPU_NUMA_NODE_ID) \
    $(wildcard include/config/SCHED_SMT) \
    $(wildcard include/config/GENERIC_ARCH_TOPOLOGY) \
  /home/kasumi/meizu-x8-linux/work/ksrc/include/linux/arch_topology.h \
  /home/kasumi/meizu-x8-linux/work/ksrc/arch/arm64/include/asm/topology.h \
  /home/kasumi/meizu-x8-linux/work/ksrc/arch/arm64/include/asm/numa.h \
  /home/kasumi/meizu-x8-linux/work/ksrc/include/asm-generic/numa.h \
    $(wildcard include/config/NUMA_EMU) \
  /home/kasumi/meizu-x8-linux/work/ksrc/include/asm-generic/topology.h \
  /home/kasumi/meizu-x8-linux/work/ksrc/include/linux/sysctl.h \
    $(wildcard include/config/SYSCTL) \
  /home/kasumi/meizu-x8-linux/work/ksrc/include/uapi/linux/sysctl.h \
  /home/kasumi/meizu-x8-linux/work/ksrc/include/linux/elf.h \
    $(wildcard include/config/ARCH_HAVE_EXTRA_ELF_NOTES) \
    $(wildcard include/config/ARCH_USE_GNU_PROPERTY) \
    $(wildcard include/config/ARCH_HAVE_ELF_PROT) \
  /home/kasumi/meizu-x8-linux/work/ksrc/arch/arm64/include/asm/elf.h \
    $(wildcard include/config/COMPAT_VDSO) \
  /home/kasumi/meizu-x8-linux/work/ksrc/arch/arm64/include/generated/asm/user.h \
  /home/kasumi/meizu-x8-linux/work/ksrc/include/asm-generic/user.h \
  /home/kasumi/meizu-x8-linux/work/ksrc/include/uapi/linux/elf.h \
  /home/kasumi/meizu-x8-linux/work/ksrc/include/uapi/linux/elf-em.h \
  /home/kasumi/meizu-x8-linux/work/ksrc/include/linux/fs.h \
    $(wildcard include/config/FANOTIFY_ACCESS_PERMISSIONS) \
    $(wildcard include/config/READ_ONLY_THP_FOR_FS) \
    $(wildcard include/config/FS_POSIX_ACL) \
    $(wildcard include/config/CGROUP_WRITEBACK) \
    $(wildcard include/config/IMA) \
    $(wildcard include/config/FILE_LOCKING) \
    $(wildcard include/config/FSNOTIFY) \
    $(wildcard include/config/EPOLL) \
    $(wildcard include/config/FS_DAX) \
    $(wildcard include/config/BLOCK) \
    $(wildcard include/config/UNICODE) \
  /home/kasumi/meizu-x8-linux/work/ksrc/include/linux/fs/super.h \
  /home/kasumi/meizu-x8-linux/work/ksrc/include/linux/fs/super_types.h \
    $(wildcard include/config/QUOTA) \
    $(wildcard include/config/FS_ENCRYPTION) \
    $(wildcard include/config/FS_VERITY) \
  /home/kasumi/meizu-x8-linux/work/ksrc/include/linux/fs_dirent.h \
  /home/kasumi/meizu-x8-linux/work/ksrc/include/linux/errseq.h \
  /home/kasumi/meizu-x8-linux/work/ksrc/include/linux/list_lru.h \
  /home/kasumi/meizu-x8-linux/work/ksrc/include/linux/shrinker.h \
    $(wildcard include/config/SHRINKER_DEBUG) \
  /home/kasumi/meizu-x8-linux/work/ksrc/include/linux/xarray.h \
    $(wildcard include/config/XARRAY_MULTI) \
  /home/kasumi/meizu-x8-linux/work/ksrc/include/linux/sched/mm.h \
    $(wildcard include/config/MMU_LAZY_TLB_REFCOUNT) \
    $(wildcard include/config/ARCH_HAS_MEMBARRIER_CALLBACKS) \
    $(wildcard include/config/ARCH_HAS_SYNC_CORE_BEFORE_USERMODE) \
  /home/kasumi/meizu-x8-linux/work/ksrc/include/linux/sync_core.h \
    $(wildcard include/config/ARCH_HAS_PREPARE_SYNC_CORE_CMD) \
  /home/kasumi/meizu-x8-linux/work/ksrc/include/linux/sched/coredump.h \
  /home/kasumi/meizu-x8-linux/work/ksrc/include/linux/list_bl.h \
  /home/kasumi/meizu-x8-linux/work/ksrc/include/linux/bit_spinlock.h \
  /home/kasumi/meizu-x8-linux/work/ksrc/include/linux/percpu-rwsem.h \
  /home/kasumi/meizu-x8-linux/work/ksrc/include/linux/rcuwait.h \
  /home/kasumi/meizu-x8-linux/work/ksrc/include/linux/sched/signal.h \
    $(wildcard include/config/SCHED_AUTOGROUP) \
    $(wildcard include/config/BSD_PROCESS_ACCT) \
    $(wildcard include/config/TASKSTATS) \
  /home/kasumi/meizu-x8-linux/work/ksrc/include/linux/rculist.h \
    $(wildcard include/config/PROVE_RCU_LIST) \
  /home/kasumi/meizu-x8-linux/work/ksrc/include/linux/signal.h \
    $(wildcard include/config/DYNAMIC_SIGFRAME) \
    $(wildcard include/config/PROC_FS) \
  /home/kasumi/meizu-x8-linux/work/ksrc/include/linux/sched/jobctl.h \
  /home/kasumi/meizu-x8-linux/work/ksrc/include/linux/sched/task.h \
    $(wildcard include/config/HAVE_EXIT_THREAD) \
    $(wildcard include/config/ARCH_WANTS_DYNAMIC_TASK_STRUCT) \
    $(wildcard include/config/HAVE_ARCH_THREAD_STRUCT_WHITELIST) \
  /home/kasumi/meizu-x8-linux/work/ksrc/include/linux/uaccess.h \
    $(wildcard include/config/ARCH_HAS_SUBPAGE_FAULTS) \
    $(wildcard include/config/HARDENED_USERCOPY) \
  /home/kasumi/meizu-x8-linux/work/ksrc/include/linux/fault-inject-usercopy.h \
    $(wildcard include/config/FAULT_INJECTION_USERCOPY) \
  /home/kasumi/meizu-x8-linux/work/ksrc/include/linux/nospec.h \
  /home/kasumi/meizu-x8-linux/work/ksrc/include/linux/ucopysize.h \
    $(wildcard include/config/HARDENED_USERCOPY_DEFAULT_ON) \
  /home/kasumi/meizu-x8-linux/work/ksrc/arch/arm64/include/asm/uaccess.h \
    $(wildcard include/config/CC_HAS_ASM_GOTO_OUTPUT) \
  /home/kasumi/meizu-x8-linux/work/ksrc/arch/arm64/include/asm/kernel-pgtable.h \
    $(wildcard include/config/RELOCATABLE) \
  /home/kasumi/meizu-x8-linux/work/ksrc/arch/arm64/include/asm/asm-extable.h \
  /home/kasumi/meizu-x8-linux/work/ksrc/arch/arm64/include/asm/mte.h \
  /home/kasumi/meizu-x8-linux/work/ksrc/arch/arm64/include/asm/extable.h \
    $(wildcard include/config/BPF_JIT) \
  /home/kasumi/meizu-x8-linux/work/ksrc/include/asm-generic/access_ok.h \
    $(wildcard include/config/ALTERNATE_USER_ADDRESS_SPACE) \
  /home/kasumi/meizu-x8-linux/work/ksrc/include/linux/cred.h \
  /home/kasumi/meizu-x8-linux/work/ksrc/include/linux/capability.h \
  /home/kasumi/meizu-x8-linux/work/ksrc/include/uapi/linux/capability.h \
  /home/kasumi/meizu-x8-linux/work/ksrc/include/linux/key.h \
    $(wildcard include/config/KEY_NOTIFICATIONS) \
    $(wildcard include/config/NET) \
  /home/kasumi/meizu-x8-linux/work/ksrc/include/linux/assoc_array.h \
    $(wildcard include/config/ASSOCIATIVE_ARRAY) \
  /home/kasumi/meizu-x8-linux/work/ksrc/include/linux/sched/user.h \
    $(wildcard include/config/VFIO_PCI_ZDEV_KVM) \
    $(wildcard include/config/IOMMUFD) \
    $(wildcard include/config/WATCH_QUEUE) \
  /home/kasumi/meizu-x8-linux/work/ksrc/include/linux/ratelimit.h \
  /home/kasumi/meizu-x8-linux/work/ksrc/include/linux/pid.h \
  /home/kasumi/meizu-x8-linux/work/ksrc/include/linux/rhashtable-types.h \
  /home/kasumi/meizu-x8-linux/work/ksrc/include/linux/posix-timers.h \
  /home/kasumi/meizu-x8-linux/work/ksrc/include/linux/alarmtimer.h \
    $(wildcard include/config/RTC_CLASS) \
  /home/kasumi/meizu-x8-linux/work/ksrc/include/linux/hrtimer.h \
    $(wildcard include/config/HIGH_RES_TIMERS) \
    $(wildcard include/config/TIME_LOW_RES) \
    $(wildcard include/config/TIMERFD) \
  /home/kasumi/meizu-x8-linux/work/ksrc/include/linux/hrtimer_defs.h \
  /home/kasumi/meizu-x8-linux/work/ksrc/include/linux/timerqueue.h \
  /home/kasumi/meizu-x8-linux/work/ksrc/include/linux/hrtimer_rearm.h \
    $(wildcard include/config/HRTIMER_REARM_DEFERRED) \
  /home/kasumi/meizu-x8-linux/work/ksrc/include/linux/rcuref.h \
  /home/kasumi/meizu-x8-linux/work/ksrc/include/linux/rcu_sync.h \
  /home/kasumi/meizu-x8-linux/work/ksrc/include/linux/quota.h \
    $(wildcard include/config/QUOTA_NETLINK_INTERFACE) \
  /home/kasumi/meizu-x8-linux/work/ksrc/include/uapi/linux/dqblk_xfs.h \
  /home/kasumi/meizu-x8-linux/work/ksrc/include/linux/dqblk_v1.h \
  /home/kasumi/meizu-x8-linux/work/ksrc/include/linux/dqblk_v2.h \
  /home/kasumi/meizu-x8-linux/work/ksrc/include/linux/dqblk_qtree.h \
  /home/kasumi/meizu-x8-linux/work/ksrc/include/linux/projid.h \
  /home/kasumi/meizu-x8-linux/work/ksrc/include/uapi/linux/quota.h \
  /home/kasumi/meizu-x8-linux/work/ksrc/include/linux/unicode.h \
  /home/kasumi/meizu-x8-linux/work/ksrc/include/linux/dcache.h \
  /home/kasumi/meizu-x8-linux/work/ksrc/include/linux/rculist_bl.h \
  /home/kasumi/meizu-x8-linux/work/ksrc/include/linux/lockref.h \
    $(wildcard include/config/ARCH_USE_CMPXCHG_LOCKREF) \
  /home/kasumi/meizu-x8-linux/work/ksrc/include/linux/stringhash.h \
    $(wildcard include/config/DCACHE_WORD_ACCESS) \
  /home/kasumi/meizu-x8-linux/work/ksrc/include/linux/hash.h \
    $(wildcard include/config/HAVE_ARCH_HASH) \
  /home/kasumi/meizu-x8-linux/work/ksrc/include/linux/vfsdebug.h \
    $(wildcard include/config/DEBUG_VFS) \
  /home/kasumi/meizu-x8-linux/work/ksrc/include/linux/wait_bit.h \
  /home/kasumi/meizu-x8-linux/work/ksrc/include/linux/kdev_t.h \
  /home/kasumi/meizu-x8-linux/work/ksrc/include/uapi/linux/kdev_t.h \
  /home/kasumi/meizu-x8-linux/work/ksrc/include/linux/path.h \
  /home/kasumi/meizu-x8-linux/work/ksrc/include/linux/radix-tree.h \
  /home/kasumi/meizu-x8-linux/work/ksrc/include/linux/semaphore.h \
  /home/kasumi/meizu-x8-linux/work/ksrc/include/linux/fcntl.h \
    $(wildcard include/config/ARCH_32BIT_OFF_T) \
  /home/kasumi/meizu-x8-linux/work/ksrc/include/uapi/linux/fcntl.h \
  /home/kasumi/meizu-x8-linux/work/ksrc/arch/arm64/include/uapi/asm/fcntl.h \
  /home/kasumi/meizu-x8-linux/work/ksrc/include/uapi/asm-generic/fcntl.h \
  /home/kasumi/meizu-x8-linux/work/ksrc/include/uapi/linux/openat2.h \
  /home/kasumi/meizu-x8-linux/work/ksrc/include/linux/migrate_mode.h \
  /home/kasumi/meizu-x8-linux/work/ksrc/include/linux/delayed_call.h \
  /home/kasumi/meizu-x8-linux/work/ksrc/include/linux/ioprio.h \
  /home/kasumi/meizu-x8-linux/work/ksrc/include/linux/sched/rt.h \
  /home/kasumi/meizu-x8-linux/work/ksrc/include/linux/iocontext.h \
    $(wildcard include/config/BLK_ICQ) \
  /home/kasumi/meizu-x8-linux/work/ksrc/include/uapi/linux/ioprio.h \
  /home/kasumi/meizu-x8-linux/work/ksrc/include/linux/mount.h \
  /home/kasumi/meizu-x8-linux/work/ksrc/include/linux/mnt_idmapping.h \
  /home/kasumi/meizu-x8-linux/work/ksrc/include/linux/slab.h \
    $(wildcard include/config/FAILSLAB) \
    $(wildcard include/config/KFENCE) \
    $(wildcard include/config/SLUB_TINY) \
    $(wildcard include/config/SLUB_DEBUG) \
    $(wildcard include/config/SLAB_BUCKETS) \
    $(wildcard include/config/KVFREE_RCU_BATCHED) \
  /home/kasumi/meizu-x8-linux/work/ksrc/include/linux/percpu-refcount.h \
  /home/kasumi/meizu-x8-linux/work/ksrc/include/linux/rw_hint.h \
  /home/kasumi/meizu-x8-linux/work/ksrc/include/linux/file_ref.h \
  /home/kasumi/meizu-x8-linux/work/ksrc/include/uapi/linux/fs.h \
  /home/kasumi/meizu-x8-linux/work/ksrc/include/linux/kobject.h \
    $(wildcard include/config/UEVENT_HELPER) \
    $(wildcard include/config/DEBUG_KOBJECT_RELEASE) \
  /home/kasumi/meizu-x8-linux/work/ksrc/include/linux/sysfs.h \
  /home/kasumi/meizu-x8-linux/work/ksrc/include/linux/kernfs.h \
    $(wildcard include/config/KERNFS) \
  /home/kasumi/meizu-x8-linux/work/ksrc/include/linux/idr.h \
  /home/kasumi/meizu-x8-linux/work/ksrc/include/linux/kobject_ns.h \
  /home/kasumi/meizu-x8-linux/work/ksrc/include/linux/moduleparam.h \
    $(wildcard include/config/ALPHA) \
    $(wildcard include/config/PPC64) \
  /home/kasumi/meizu-x8-linux/work/ksrc/include/linux/rbtree_latch.h \
  /home/kasumi/meizu-x8-linux/work/ksrc/include/linux/error-injection.h \
  /home/kasumi/meizu-x8-linux/work/ksrc/include/asm-generic/error-injection.h \
  /home/kasumi/meizu-x8-linux/work/ksrc/arch/arm64/include/asm/module.h \
  /home/kasumi/meizu-x8-linux/work/ksrc/include/asm-generic/module.h \
    $(wildcard include/config/HAVE_MOD_ARCH_SPECIFIC) \
  /home/kasumi/meizu-x8-linux/work/ksrc/include/linux/i2c.h \
    $(wildcard include/config/I2C) \
    $(wildcard include/config/I2C_SLAVE) \
    $(wildcard include/config/I2C_BOARDINFO) \
    $(wildcard include/config/I2C_MUX) \
    $(wildcard include/config/ACPI) \
  /home/kasumi/meizu-x8-linux/work/ksrc/include/linux/acpi.h \
    $(wildcard include/config/ACPI_TABLE_LIB) \
    $(wildcard include/config/ACPI_DEBUGGER) \
    $(wildcard include/config/X86) \
    $(wildcard include/config/LOONGARCH) \
    $(wildcard include/config/RISCV) \
    $(wildcard include/config/ACPI_PROCESSOR_CSTATE) \
    $(wildcard include/config/ACPI_HOTPLUG_CPU) \
    $(wildcard include/config/ACPI_HOTPLUG_IOAPIC) \
    $(wildcard include/config/X86_IO_APIC) \
    $(wildcard include/config/PCI) \
    $(wildcard include/config/ACPI_WMI) \
    $(wildcard include/config/ACPI_THERMAL_LIB) \
    $(wildcard include/config/ACPI_HMAT) \
    $(wildcard include/config/ACPI_NUMA) \
    $(wildcard include/config/HIBERNATION) \
    $(wildcard include/config/PM_SLEEP) \
    $(wildcard include/config/ACPI_HOTPLUG_MEMORY) \
    $(wildcard include/config/ACPI_CONTAINER) \
    $(wildcard include/config/ACPI_GTDT) \
    $(wildcard include/config/ACPI_MRRM) \
    $(wildcard include/config/SUSPEND) \
    $(wildcard include/config/PM) \
    $(wildcard include/config/ACPI_EC) \
    $(wildcard include/config/GPIOLIB) \
    $(wildcard include/config/ACPI_TABLE_UPGRADE) \
    $(wildcard include/config/ACPI_WATCHDOG) \
    $(wildcard include/config/ACPI_SPCR_TABLE) \
    $(wildcard include/config/ACPI_GENERIC_GSI) \
    $(wildcard include/config/ACPI_LPIT) \
    $(wildcard include/config/ACPI_PROCESSOR_IDLE) \
    $(wildcard include/config/ACPI_PPTT) \
    $(wildcard include/config/ACPI_PCC) \
    $(wildcard include/config/ACPI_FFH) \
  /home/kasumi/meizu-x8-linux/work/ksrc/include/linux/ioport.h \
  /home/kasumi/meizu-x8-linux/work/ksrc/include/linux/resource_ext.h \
  /home/kasumi/meizu-x8-linux/work/ksrc/include/linux/device.h \
    $(wildcard include/config/GENERIC_MSI_IRQ) \
    $(wildcard include/config/ENERGY_MODEL) \
    $(wildcard include/config/PINCTRL) \
    $(wildcard include/config/ARCH_HAS_DMA_OPS) \
    $(wildcard include/config/DMA_DECLARE_COHERENT) \
    $(wildcard include/config/DMA_CMA) \
    $(wildcard include/config/SWIOTLB) \
    $(wildcard include/config/SWIOTLB_DYNAMIC) \
    $(wildcard include/config/ARCH_HAS_SYNC_DMA_FOR_DEVICE) \
    $(wildcard include/config/ARCH_HAS_SYNC_DMA_FOR_CPU) \
    $(wildcard include/config/ARCH_HAS_SYNC_DMA_FOR_CPU_ALL) \
    $(wildcard include/config/DMA_OPS_BYPASS) \
    $(wildcard include/config/DMA_NEED_SYNC) \
    $(wildcard include/config/IOMMU_DMA) \
    $(wildcard include/config/DEVTMPFS) \
  /home/kasumi/meizu-x8-linux/work/ksrc/include/linux/dev_printk.h \
  /home/kasumi/meizu-x8-linux/work/ksrc/include/linux/energy_model.h \
  /home/kasumi/meizu-x8-linux/work/ksrc/include/linux/sched/cpufreq.h \
    $(wildcard include/config/CPU_FREQ) \
  /home/kasumi/meizu-x8-linux/work/ksrc/include/linux/sched/topology.h \
    $(wildcard include/config/SCHED_CLUSTER) \
    $(wildcard include/config/SCHED_MC) \
    $(wildcard include/config/CPU_FREQ_GOV_SCHEDUTIL) \
  /home/kasumi/meizu-x8-linux/work/ksrc/include/linux/sched/idle.h \
  /home/kasumi/meizu-x8-linux/work/ksrc/include/linux/sched/sd_flags.h \
  /home/kasumi/meizu-x8-linux/work/ksrc/include/linux/klist.h \
  /home/kasumi/meizu-x8-linux/work/ksrc/include/linux/pm.h \
    $(wildcard include/config/VT_CONSOLE_SLEEP) \
    $(wildcard include/config/CXL_SUSPEND) \
    $(wildcard include/config/PM_CLK) \
    $(wildcard include/config/PM_GENERIC_DOMAINS) \
  /home/kasumi/meizu-x8-linux/work/ksrc/include/linux/device/bus.h \
  /home/kasumi/meizu-x8-linux/work/ksrc/include/linux/device/class.h \
  /home/kasumi/meizu-x8-linux/work/ksrc/include/linux/device/devres.h \
    $(wildcard include/config/HAS_IOMEM) \
  /home/kasumi/meizu-x8-linux/work/ksrc/include/linux/device/driver.h \
  /home/kasumi/meizu-x8-linux/work/ksrc/arch/arm64/include/asm/device.h \
  /home/kasumi/meizu-x8-linux/work/ksrc/include/linux/pm_wakeup.h \
  /home/kasumi/meizu-x8-linux/work/ksrc/include/linux/mod_devicetable.h \
  /home/kasumi/meizu-x8-linux/work/ksrc/include/uapi/linux/mei.h \
  /home/kasumi/meizu-x8-linux/work/ksrc/include/uapi/linux/mei_uuid.h \
  /home/kasumi/meizu-x8-linux/work/ksrc/include/linux/property.h \
  /home/kasumi/meizu-x8-linux/work/ksrc/include/linux/fwnode.h \
  /home/kasumi/meizu-x8-linux/work/ksrc/include/linux/node.h \
    $(wildcard include/config/HMEM_REPORTING) \
  /home/kasumi/meizu-x8-linux/work/ksrc/include/acpi/acpi.h \
  /home/kasumi/meizu-x8-linux/work/ksrc/include/acpi/platform/acenv.h \
  /home/kasumi/meizu-x8-linux/work/ksrc/include/acpi/platform/acgcc.h \
  /home/kasumi/meizu-x8-linux/work/ksrc/include/acpi/platform/aclinux.h \
    $(wildcard include/config/ACPI_REDUCED_HARDWARE_ONLY) \
    $(wildcard include/config/ACPI_DEBUG) \
  /home/kasumi/meizu-x8-linux/work/ksrc/include/linux/ctype.h \
  /home/kasumi/meizu-x8-linux/work/ksrc/include/acpi/acnames.h \
  /home/kasumi/meizu-x8-linux/work/ksrc/include/acpi/actypes.h \
  /home/kasumi/meizu-x8-linux/work/ksrc/include/acpi/acexcep.h \
  /home/kasumi/meizu-x8-linux/work/ksrc/include/acpi/actbl.h \
  /home/kasumi/meizu-x8-linux/work/ksrc/include/acpi/actbl1.h \
  /home/kasumi/meizu-x8-linux/work/ksrc/include/acpi/actbl2.h \
  /home/kasumi/meizu-x8-linux/work/ksrc/include/acpi/actbl3.h \
  /home/kasumi/meizu-x8-linux/work/ksrc/include/acpi/acrestyp.h \
  /home/kasumi/meizu-x8-linux/work/ksrc/include/acpi/platform/acenvex.h \
  /home/kasumi/meizu-x8-linux/work/ksrc/include/acpi/platform/aclinuxex.h \
  /home/kasumi/meizu-x8-linux/work/ksrc/include/acpi/platform/acgccex.h \
  /home/kasumi/meizu-x8-linux/work/ksrc/include/acpi/acoutput.h \
  /home/kasumi/meizu-x8-linux/work/ksrc/include/acpi/acpiosxf.h \
  /home/kasumi/meizu-x8-linux/work/ksrc/include/acpi/acpixf.h \
  /home/kasumi/meizu-x8-linux/work/ksrc/include/acpi/acconfig.h \
  /home/kasumi/meizu-x8-linux/work/ksrc/include/acpi/acbuffer.h \
  /home/kasumi/meizu-x8-linux/work/ksrc/include/acpi/acpi_numa.h \
  /home/kasumi/meizu-x8-linux/work/ksrc/include/linux/regulator/consumer.h \
    $(wildcard include/config/REGULATOR) \
  /home/kasumi/meizu-x8-linux/work/ksrc/include/linux/suspend.h \
    $(wildcard include/config/VT) \
    $(wildcard include/config/HIBERNATION_SNAPSHOT_DEV) \
    $(wildcard include/config/PM_SLEEP_DEBUG) \
    $(wildcard include/config/PM_AUTOSLEEP) \
  /home/kasumi/meizu-x8-linux/work/ksrc/include/linux/swap.h \
    $(wildcard include/config/DEVICE_PRIVATE) \
    $(wildcard include/config/THP_SWAP) \
  /home/kasumi/meizu-x8-linux/work/ksrc/include/linux/memcontrol.h \
    $(wildcard include/config/MEMCG_NMI_SAFETY_REQUIRES_ATOMIC) \
  /home/kasumi/meizu-x8-linux/work/ksrc/include/linux/cgroup.h \
    $(wildcard include/config/DEBUG_CGROUP_REF) \
    $(wildcard include/config/CGROUP_CPUACCT) \
    $(wildcard include/config/SOCK_CGROUP_DATA) \
    $(wildcard include/config/CGROUP_DATA) \
    $(wildcard include/config/CGROUP_BPF) \
  /home/kasumi/meizu-x8-linux/work/ksrc/include/uapi/linux/cgroupstats.h \
  /home/kasumi/meizu-x8-linux/work/ksrc/include/uapi/linux/taskstats.h \
  /home/kasumi/meizu-x8-linux/work/ksrc/include/linux/seq_file.h \
  /home/kasumi/meizu-x8-linux/work/ksrc/include/linux/string_helpers.h \
  /home/kasumi/meizu-x8-linux/work/ksrc/include/linux/string_choices.h \
  /home/kasumi/meizu-x8-linux/work/ksrc/include/linux/ns_common.h \
  /home/kasumi/meizu-x8-linux/work/ksrc/include/linux/ns/ns_common_types.h \
    $(wildcard include/config/IPC_NS) \
    $(wildcard include/config/NET_NS) \
    $(wildcard include/config/PID_NS) \
    $(wildcard include/config/TIME_NS) \
    $(wildcard include/config/UTS_NS) \
  /home/kasumi/meizu-x8-linux/work/ksrc/include/linux/ns/nstree_types.h \
  /home/kasumi/meizu-x8-linux/work/ksrc/include/uapi/linux/nsfs.h \
  /home/kasumi/meizu-x8-linux/work/ksrc/include/linux/nsproxy.h \
  /home/kasumi/meizu-x8-linux/work/ksrc/include/linux/user_namespace.h \
    $(wildcard include/config/INOTIFY_USER) \
    $(wildcard include/config/FANOTIFY) \
    $(wildcard include/config/BINFMT_MISC) \
    $(wildcard include/config/PERSISTENT_KEYRINGS) \
  /home/kasumi/meizu-x8-linux/work/ksrc/include/linux/rculist_nulls.h \
  /home/kasumi/meizu-x8-linux/work/ksrc/include/linux/kernel_stat.h \
    $(wildcard include/config/GENERIC_IRQ_STAT_SNAPSHOT) \
  /home/kasumi/meizu-x8-linux/work/ksrc/include/linux/interrupt.h \
    $(wildcard include/config/IRQ_FORCED_THREADING) \
    $(wildcard include/config/GENERIC_IRQ_PROBE) \
  /home/kasumi/meizu-x8-linux/work/ksrc/include/linux/irqreturn.h \
  /home/kasumi/meizu-x8-linux/work/ksrc/include/linux/hardirq.h \
  /home/kasumi/meizu-x8-linux/work/ksrc/include/linux/context_tracking_state.h \
    $(wildcard include/config/CONTEXT_TRACKING_USER) \
    $(wildcard include/config/CONTEXT_TRACKING) \
    $(wildcard include/config/RCU_DYNTICKS_TORTURE) \
  /home/kasumi/meizu-x8-linux/work/ksrc/include/linux/ftrace_irq.h \
    $(wildcard include/config/HWLAT_TRACER) \
    $(wildcard include/config/OSNOISE_TRACER) \
  /home/kasumi/meizu-x8-linux/work/ksrc/include/linux/vtime.h \
    $(wildcard include/config/VIRT_CPU_ACCOUNTING) \
    $(wildcard include/config/IRQ_TIME_ACCOUNTING) \
  /home/kasumi/meizu-x8-linux/work/ksrc/arch/arm64/include/asm/hardirq.h \
  /home/kasumi/meizu-x8-linux/work/ksrc/arch/arm64/include/asm/irq.h \
  /home/kasumi/meizu-x8-linux/work/ksrc/include/asm-generic/irq.h \
  /home/kasumi/meizu-x8-linux/work/ksrc/arch/arm64/include/asm/kvm_arm.h \
  /home/kasumi/meizu-x8-linux/work/ksrc/include/asm-generic/hardirq.h \
  /home/kasumi/meizu-x8-linux/work/ksrc/include/linux/irq.h \
    $(wildcard include/config/GENERIC_IRQ_EFFECTIVE_AFF_MASK) \
    $(wildcard include/config/GENERIC_IRQ_IPI) \
    $(wildcard include/config/IRQ_DOMAIN_HIERARCHY) \
    $(wildcard include/config/DEPRECATED_IRQ_CPU_ONOFFLINE) \
    $(wildcard include/config/GENERIC_IRQ_MIGRATION) \
    $(wildcard include/config/GENERIC_PENDING_IRQ) \
    $(wildcard include/config/HARDIRQS_SW_RESEND) \
    $(wildcard include/config/GENERIC_IRQ_CHIP) \
    $(wildcard include/config/GENERIC_IRQ_MULTI_HANDLER) \
  /home/kasumi/meizu-x8-linux/work/ksrc/include/linux/irqhandler.h \
  /home/kasumi/meizu-x8-linux/work/ksrc/include/linux/io.h \
    $(wildcard include/config/HAS_IOPORT_MAP) \
    $(wildcard include/config/STRICT_DEVMEM) \
  /home/kasumi/meizu-x8-linux/work/ksrc/arch/arm64/include/asm/io.h \
  /home/kasumi/meizu-x8-linux/work/ksrc/include/linux/pgtable.h \
    $(wildcard include/config/HIGHPTE) \
    $(wildcard include/config/ARCH_HAS_NONLEAF_PMD_YOUNG) \
    $(wildcard include/config/ARCH_HAS_HW_PTE_YOUNG) \
    $(wildcard include/config/GUP_GET_PXX_LOW_HIGH) \
    $(wildcard include/config/ARCH_WANT_PMD_MKWRITE) \
    $(wildcard include/config/HAVE_ARCH_TRANSPARENT_HUGEPAGE_PUD) \
    $(wildcard include/config/MEM_SOFT_DIRTY) \
    $(wildcard include/config/HAVE_ARCH_SOFT_DIRTY) \
    $(wildcard include/config/ARCH_ENABLE_THP_MIGRATION) \
    $(wildcard include/config/HAVE_ARCH_HUGE_VMAP) \
    $(wildcard include/config/X86_ESPFIX64) \
  /home/kasumi/meizu-x8-linux/work/ksrc/arch/arm64/include/asm/pgtable.h \
    $(wildcard include/config/ARCH_SUPPORTS_PMD_PFNMAP) \
    $(wildcard include/config/PAGE_TABLE_CHECK) \
    $(wildcard include/config/ARM64_CONTPTE) \
  /home/kasumi/meizu-x8-linux/work/ksrc/arch/arm64/include/asm/proc-fns.h \
  /home/kasumi/meizu-x8-linux/work/ksrc/arch/arm64/include/asm/tlbflush.h \
  /home/kasumi/meizu-x8-linux/work/ksrc/include/linux/mmu_notifier.h \
  /home/kasumi/meizu-x8-linux/work/ksrc/include/linux/mmap_lock.h \
  /home/kasumi/meizu-x8-linux/work/ksrc/include/linux/interval_tree.h \
  /home/kasumi/meizu-x8-linux/work/ksrc/arch/arm64/include/asm/fixmap.h \
    $(wildcard include/config/ACPI_APEI_GHES) \
    $(wildcard include/config/ARM_SDE_INTERFACE) \
  /home/kasumi/meizu-x8-linux/work/ksrc/include/asm-generic/fixmap.h \
  /home/kasumi/meizu-x8-linux/work/ksrc/arch/arm64/include/asm/por.h \
  /home/kasumi/meizu-x8-linux/work/ksrc/include/linux/page_table_check.h \
  /home/kasumi/meizu-x8-linux/work/ksrc/include/asm-generic/pgtable_uffd.h \
    $(wildcard include/config/PTE_MARKER_UFFD_WP) \
  /home/kasumi/meizu-x8-linux/work/ksrc/arch/arm64/include/generated/asm/early_ioremap.h \
  /home/kasumi/meizu-x8-linux/work/ksrc/include/asm-generic/early_ioremap.h \
    $(wildcard include/config/GENERIC_EARLY_IOREMAP) \
  /home/kasumi/meizu-x8-linux/work/ksrc/include/asm-generic/io.h \
    $(wildcard include/config/GENERIC_IOMAP) \
    $(wildcard include/config/TRACE_MMIO_ACCESS) \
    $(wildcard include/config/HAS_IOPORT) \
    $(wildcard include/config/GENERIC_IOREMAP) \
  /home/kasumi/meizu-x8-linux/work/ksrc/include/asm-generic/pci_iomap.h \
    $(wildcard include/config/NO_GENERIC_PCI_IOPORT_MAP) \
    $(wildcard include/config/GENERIC_PCI_IOMAP) \
  /home/kasumi/meizu-x8-linux/work/ksrc/include/linux/logic_pio.h \
    $(wildcard include/config/INDIRECT_PIO) \
  /home/kasumi/meizu-x8-linux/work/ksrc/arch/arm64/include/generated/asm/irq_regs.h \
  /home/kasumi/meizu-x8-linux/work/ksrc/include/asm-generic/irq_regs.h \
  /home/kasumi/meizu-x8-linux/work/ksrc/include/linux/irqdesc.h \
    $(wildcard include/config/GENERIC_IRQ_DEBUGFS) \
    $(wildcard include/config/SPARSE_IRQ) \
    $(wildcard include/config/IRQ_DOMAIN) \
  /home/kasumi/meizu-x8-linux/work/ksrc/include/linux/irq_work.h \
    $(wildcard include/config/IRQ_WORK) \
  /home/kasumi/meizu-x8-linux/work/ksrc/arch/arm64/include/asm/irq_work.h \
  /home/kasumi/meizu-x8-linux/work/ksrc/arch/arm64/include/generated/asm/hw_irq.h \
  /home/kasumi/meizu-x8-linux/work/ksrc/include/asm-generic/hw_irq.h \
  /home/kasumi/meizu-x8-linux/work/ksrc/include/linux/cgroup-defs.h \
    $(wildcard include/config/EXT_SUB_SCHED) \
    $(wildcard include/config/CGROUP_NET_CLASSID) \
    $(wildcard include/config/CGROUP_NET_PRIO) \
  /home/kasumi/meizu-x8-linux/work/ksrc/include/linux/u64_stats_sync.h \
  /home/kasumi/meizu-x8-linux/work/ksrc/arch/arm64/include/generated/asm/local64.h \
  /home/kasumi/meizu-x8-linux/work/ksrc/include/asm-generic/local64.h \
  /home/kasumi/meizu-x8-linux/work/ksrc/arch/arm64/include/generated/asm/local.h \
  /home/kasumi/meizu-x8-linux/work/ksrc/include/asm-generic/local.h \
  /home/kasumi/meizu-x8-linux/work/ksrc/include/linux/bpf-cgroup-defs.h \
    $(wildcard include/config/BPF_LSM) \
  /home/kasumi/meizu-x8-linux/work/ksrc/include/linux/psi_types.h \
  /home/kasumi/meizu-x8-linux/work/ksrc/include/linux/kthread.h \
  /home/kasumi/meizu-x8-linux/work/ksrc/include/linux/cgroup_subsys.h \
    $(wildcard include/config/CGROUP_DEVICE) \
    $(wildcard include/config/CGROUP_FREEZER) \
    $(wildcard include/config/CGROUP_PERF) \
    $(wildcard include/config/CGROUP_HUGETLB) \
    $(wildcard include/config/CGROUP_PIDS) \
    $(wildcard include/config/CGROUP_RDMA) \
    $(wildcard include/config/CGROUP_MISC) \
    $(wildcard include/config/CGROUP_DMEM) \
    $(wildcard include/config/CGROUP_DEBUG) \
  /home/kasumi/meizu-x8-linux/work/ksrc/include/linux/cgroup_namespace.h \
  /home/kasumi/meizu-x8-linux/work/ksrc/include/linux/cgroup_refcnt.h \
  /home/kasumi/meizu-x8-linux/work/ksrc/include/linux/vm_event_item.h \
    $(wildcard include/config/BALLOON) \
    $(wildcard include/config/BALLOON_MIGRATION) \
    $(wildcard include/config/DEBUG_TLBFLUSH) \
    $(wildcard include/config/PER_VMA_LOCK_STATS) \
  /home/kasumi/meizu-x8-linux/work/ksrc/include/linux/page_counter.h \
  /home/kasumi/meizu-x8-linux/work/ksrc/include/linux/vmpressure.h \
  /home/kasumi/meizu-x8-linux/work/ksrc/include/linux/eventfd.h \
  /home/kasumi/meizu-x8-linux/work/ksrc/include/uapi/linux/eventfd.h \
  /home/kasumi/meizu-x8-linux/work/ksrc/include/linux/mm.h \
    $(wildcard include/config/HAVE_ARCH_MMAP_RND_BITS) \
    $(wildcard include/config/HAVE_ARCH_MMAP_RND_COMPAT_BITS) \
    $(wildcard include/config/PPC32) \
    $(wildcard include/config/X86_USER_SHADOW_STACK) \
    $(wildcard include/config/RISCV_USER_CFI) \
    $(wildcard include/config/ARCH_HAS_PKEYS) \
    $(wildcard include/config/ARCH_PKEY_BITS) \
    $(wildcard include/config/PARISC) \
    $(wildcard include/config/SPARC64) \
    $(wildcard include/config/HAVE_ARCH_USERFAULTFD_MINOR) \
    $(wildcard include/config/MSEAL_SYSTEM_MAPPINGS) \
    $(wildcard include/config/FIND_NORMAL_PAGE) \
    $(wildcard include/config/SHMEM) \
    $(wildcard include/config/ARCH_HAS_PTE_SPECIAL) \
    $(wildcard include/config/ARCH_SUPPORTS_PUD_PFNMAP) \
    $(wildcard include/config/ASYNC_KERNEL_PGTABLE_FREE) \
    $(wildcard include/config/SPLIT_PTE_PTLOCKS) \
    $(wildcard include/config/DEBUG_VM_RB) \
    $(wildcard include/config/PAGE_POISONING) \
    $(wildcard include/config/INIT_ON_ALLOC_DEFAULT_ON) \
    $(wildcard include/config/INIT_ON_FREE_DEFAULT_ON) \
    $(wildcard include/config/DEBUG_PAGEALLOC) \
    $(wildcard include/config/ARCH_WANT_OPTIMIZE_DAX_VMEMMAP) \
    $(wildcard include/config/HUGETLBFS) \
    $(wildcard include/config/MAPPING_DIRTY_HELPERS) \
    $(wildcard include/config/PAGE_POOL) \
  /home/kasumi/meizu-x8-linux/work/ksrc/include/linux/pgalloc_tag.h \
  /home/kasumi/meizu-x8-linux/work/ksrc/include/linux/range.h \
  /home/kasumi/meizu-x8-linux/work/ksrc/include/linux/page_ext.h \
  /home/kasumi/meizu-x8-linux/work/ksrc/include/linux/stacktrace.h \
    $(wildcard include/config/ARCH_STACKWALK) \
    $(wildcard include/config/STACKTRACE) \
    $(wildcard include/config/HAVE_RELIABLE_STACKTRACE) \
  /home/kasumi/meizu-x8-linux/work/ksrc/include/linux/page_ref.h \
    $(wildcard include/config/DEBUG_PAGE_REF) \
  /home/kasumi/meizu-x8-linux/work/ksrc/include/linux/memremap.h \
    $(wildcard include/config/PCI_P2PDMA) \
  /home/kasumi/meizu-x8-linux/work/ksrc/include/linux/cacheinfo.h \
    $(wildcard include/config/ARCH_HAS_CPU_CACHE_ALIASING) \
  /home/kasumi/meizu-x8-linux/work/ksrc/include/linux/cpuhplock.h \
  /home/kasumi/meizu-x8-linux/work/ksrc/include/linux/iommu-debug-pagealloc.h \
    $(wildcard include/config/IOMMU_DEBUG_PAGEALLOC) \
  /home/kasumi/meizu-x8-linux/work/ksrc/include/linux/huge_mm.h \
    $(wildcard include/config/PGTABLE_HAS_HUGE_LEAVES) \
    $(wildcard include/config/PERSISTENT_HUGE_ZERO_FOLIO) \
  /home/kasumi/meizu-x8-linux/work/ksrc/include/linux/vmstat.h \
    $(wildcard include/config/VM_EVENT_COUNTERS) \
  /home/kasumi/meizu-x8-linux/work/ksrc/include/linux/writeback.h \
  /home/kasumi/meizu-x8-linux/work/ksrc/include/linux/flex_proportions.h \
  /home/kasumi/meizu-x8-linux/work/ksrc/include/linux/backing-dev-defs.h \
  /home/kasumi/meizu-x8-linux/work/ksrc/include/linux/blk_types.h \
    $(wildcard include/config/FAIL_MAKE_REQUEST) \
    $(wildcard include/config/BLK_CGROUP_IOCOST) \
    $(wildcard include/config/BLK_INLINE_ENCRYPTION) \
    $(wildcard include/config/BLK_DEV_INTEGRITY) \
  /home/kasumi/meizu-x8-linux/work/ksrc/include/linux/bvec.h \
  /home/kasumi/meizu-x8-linux/work/ksrc/include/linux/highmem.h \
  /home/kasumi/meizu-x8-linux/work/ksrc/include/linux/cacheflush.h \
  /home/kasumi/meizu-x8-linux/work/ksrc/arch/arm64/include/asm/cacheflush.h \
  /home/kasumi/meizu-x8-linux/work/ksrc/include/linux/kgdb.h \
    $(wildcard include/config/HAVE_ARCH_KGDB) \
    $(wildcard include/config/KGDB) \
    $(wildcard include/config/KGDB_HONOUR_BLOCKLIST) \
  /home/kasumi/meizu-x8-linux/work/ksrc/include/linux/kprobes.h \
    $(wildcard include/config/KRETPROBE_ON_RETHOOK) \
    $(wildcard include/config/OPTPROBES) \
    $(wildcard include/config/KPROBES_ON_FTRACE) \
  /home/kasumi/meizu-x8-linux/work/ksrc/include/linux/ftrace.h \
    $(wildcard include/config/TRACER_SNAPSHOT) \
    $(wildcard include/config/HAVE_FUNCTION_GRAPH_FREGS) \
    $(wildcard include/config/FUNCTION_TRACER) \
    $(wildcard include/config/HAVE_DYNAMIC_FTRACE_WITH_ARGS) \
    $(wildcard include/config/HAVE_FTRACE_REGS_HAVING_PT_REGS) \
    $(wildcard include/config/HAVE_REGS_AND_STACK_ACCESS_API) \
    $(wildcard include/config/DYNAMIC_FTRACE_WITH_REGS) \
    $(wildcard include/config/DYNAMIC_FTRACE_WITH_ARGS) \
    $(wildcard include/config/DYNAMIC_FTRACE_WITH_DIRECT_CALLS) \
    $(wildcard include/config/DYNAMIC_FTRACE_WITH_JMP) \
    $(wildcard include/config/STACK_TRACER) \
    $(wildcard include/config/DYNAMIC_FTRACE_WITH_CALL_OPS) \
    $(wildcard include/config/FRAME_POINTER) \
    $(wildcard include/config/FUNCTION_GRAPH_RETVAL) \
    $(wildcard include/config/FTRACE_SYSCALLS) \
  /home/kasumi/meizu-x8-linux/work/ksrc/include/linux/trace_recursion.h \
    $(wildcard include/config/FTRACE_RECORD_RECURSION) \
    $(wildcard include/config/FTRACE_VALIDATE_RCU_IS_WATCHING) \
  /home/kasumi/meizu-x8-linux/work/ksrc/include/linux/trace_clock.h \
  /home/kasumi/meizu-x8-linux/work/ksrc/arch/arm64/include/generated/asm/trace_clock.h \
  /home/kasumi/meizu-x8-linux/work/ksrc/include/asm-generic/trace_clock.h \
  /home/kasumi/meizu-x8-linux/work/ksrc/include/linux/kallsyms.h \
    $(wildcard include/config/KALLSYMS_ALL) \
  /home/kasumi/meizu-x8-linux/work/ksrc/include/linux/ptrace.h \
  /home/kasumi/meizu-x8-linux/work/ksrc/include/linux/pid_namespace.h \
    $(wildcard include/config/MEMFD_CREATE) \
  /home/kasumi/meizu-x8-linux/work/ksrc/include/uapi/linux/ptrace.h \
  /home/kasumi/meizu-x8-linux/work/ksrc/include/linux/seccomp.h \
    $(wildcard include/config/HAVE_ARCH_SECCOMP_FILTER) \
    $(wildcard include/config/SECCOMP_FILTER) \
    $(wildcard include/config/CHECKPOINT_RESTORE) \
    $(wildcard include/config/SECCOMP_CACHE_DEBUG) \
  /home/kasumi/meizu-x8-linux/work/ksrc/include/uapi/linux/seccomp.h \
  /home/kasumi/meizu-x8-linux/work/ksrc/arch/arm64/include/asm/seccomp.h \
  /home/kasumi/meizu-x8-linux/work/ksrc/arch/arm64/include/generated/asm/unistd_compat_32.h \
  /home/kasumi/meizu-x8-linux/work/ksrc/include/asm-generic/seccomp.h \
  /home/kasumi/meizu-x8-linux/work/ksrc/include/uapi/linux/unistd.h \
  /home/kasumi/meizu-x8-linux/work/ksrc/arch/arm64/include/asm/unistd.h \
  /home/kasumi/meizu-x8-linux/work/ksrc/arch/arm64/include/generated/uapi/asm/unistd_64.h \
  /home/kasumi/meizu-x8-linux/work/ksrc/arch/arm64/include/asm/ftrace.h \
  /home/kasumi/meizu-x8-linux/work/ksrc/include/linux/compat.h \
    $(wildcard include/config/ARCH_HAS_SYSCALL_WRAPPER) \
    $(wildcard include/config/X86_X32_ABI) \
    $(wildcard include/config/COMPAT_OLD_SIGACTION) \
    $(wildcard include/config/ODD_RT_SIGACTION) \
  /home/kasumi/meizu-x8-linux/work/ksrc/include/linux/sem.h \
  /home/kasumi/meizu-x8-linux/work/ksrc/include/uapi/linux/sem.h \
  /home/kasumi/meizu-x8-linux/work/ksrc/include/linux/ipc.h \
  /home/kasumi/meizu-x8-linux/work/ksrc/include/uapi/linux/ipc.h \
  /home/kasumi/meizu-x8-linux/work/ksrc/arch/arm64/include/generated/uapi/asm/ipcbuf.h \
  /home/kasumi/meizu-x8-linux/work/ksrc/include/uapi/asm-generic/ipcbuf.h \
  /home/kasumi/meizu-x8-linux/work/ksrc/arch/arm64/include/generated/uapi/asm/sembuf.h \
  /home/kasumi/meizu-x8-linux/work/ksrc/include/uapi/asm-generic/sembuf.h \
  /home/kasumi/meizu-x8-linux/work/ksrc/include/linux/socket.h \
  /home/kasumi/meizu-x8-linux/work/ksrc/arch/arm64/include/generated/uapi/asm/socket.h \
  /home/kasumi/meizu-x8-linux/work/ksrc/include/uapi/asm-generic/socket.h \
  /home/kasumi/meizu-x8-linux/work/ksrc/arch/arm64/include/generated/uapi/asm/sockios.h \
  /home/kasumi/meizu-x8-linux/work/ksrc/include/uapi/asm-generic/sockios.h \
  /home/kasumi/meizu-x8-linux/work/ksrc/include/uapi/linux/sockios.h \
  /home/kasumi/meizu-x8-linux/work/ksrc/include/linux/uio.h \
    $(wildcard include/config/ARCH_HAS_COPY_MC) \
  /home/kasumi/meizu-x8-linux/work/ksrc/include/uapi/linux/uio.h \
  /home/kasumi/meizu-x8-linux/work/ksrc/include/uapi/linux/socket.h \
  /home/kasumi/meizu-x8-linux/work/ksrc/include/uapi/linux/if.h \
  /home/kasumi/meizu-x8-linux/work/ksrc/include/uapi/linux/libc-compat.h \
  /home/kasumi/meizu-x8-linux/work/ksrc/include/uapi/linux/hdlc/ioctl.h \
  /home/kasumi/meizu-x8-linux/work/ksrc/include/uapi/linux/aio_abi.h \
  /home/kasumi/meizu-x8-linux/work/ksrc/arch/arm64/include/asm/syscall_wrapper.h \
  /home/kasumi/meizu-x8-linux/work/ksrc/include/linux/ftrace_regs.h \
  /home/kasumi/meizu-x8-linux/work/ksrc/include/linux/objpool.h \
  /home/kasumi/meizu-x8-linux/work/ksrc/include/linux/rethook.h \
  /home/kasumi/meizu-x8-linux/work/ksrc/arch/arm64/include/asm/kprobes.h \
  /home/kasumi/meizu-x8-linux/work/ksrc/include/asm-generic/kprobes.h \
  /home/kasumi/meizu-x8-linux/work/ksrc/arch/arm64/include/asm/kgdb.h \
  /home/kasumi/meizu-x8-linux/work/ksrc/include/asm-generic/cacheflush.h \
  /home/kasumi/meizu-x8-linux/work/ksrc/include/linux/kmsan.h \
  /home/kasumi/meizu-x8-linux/work/ksrc/include/linux/dma-direction.h \
  /home/kasumi/meizu-x8-linux/work/ksrc/include/linux/highmem-internal.h \
  /home/kasumi/meizu-x8-linux/work/ksrc/include/linux/folio_batch.h \
  /home/kasumi/meizu-x8-linux/work/ksrc/include/linux/bio.h \
    $(wildcard include/config/BLK_DEV_ZONED) \
  /home/kasumi/meizu-x8-linux/work/ksrc/include/linux/mempool.h \
  /home/kasumi/meizu-x8-linux/work/ksrc/include/linux/pagemap.h \
  /home/kasumi/meizu-x8-linux/work/ksrc/include/linux/hugetlb_inline.h \
  /home/kasumi/meizu-x8-linux/work/ksrc/include/uapi/linux/mempolicy.h \
  /home/kasumi/meizu-x8-linux/work/ksrc/include/linux/freezer.h \
  /home/kasumi/meizu-x8-linux/work/ksrc/include/uapi/regulator/regulator.h \
  /home/kasumi/meizu-x8-linux/work/ksrc/include/linux/rtmutex.h \
    $(wildcard include/config/DEBUG_RT_MUTEXES) \
  /home/kasumi/meizu-x8-linux/work/ksrc/include/linux/irqdomain.h \
    $(wildcard include/config/IRQ_DOMAIN_NOMAP) \
  /home/kasumi/meizu-x8-linux/work/ksrc/include/linux/irqdomain_defs.h \
  /home/kasumi/meizu-x8-linux/work/ksrc/include/linux/of.h \
    $(wildcard include/config/OF_DYNAMIC) \
    $(wildcard include/config/SPARC) \
    $(wildcard include/config/OF_PROMTREE) \
    $(wildcard include/config/OF_KOBJ) \
    $(wildcard include/config/OF_NUMA) \
    $(wildcard include/config/OF_OVERLAY) \
  /home/kasumi/meizu-x8-linux/work/ksrc/include/uapi/linux/i2c.h \
  /home/kasumi/meizu-x8-linux/work/ksrc/include/sound/core.h \
    $(wildcard include/config/SND_DYNAMIC_MINORS) \
    $(wildcard include/config/SND_MAX_CARDS) \
    $(wildcard include/config/SND_MAJOR) \
    $(wildcard include/config/SND_CTL_FAST_LOOKUP) \
    $(wildcard include/config/SND_DEBUG) \
    $(wildcard include/config/SND_CTL_DEBUG) \
    $(wildcard include/config/SND_MIXER_OSS) \
    $(wildcard include/config/SND_OSSEMUL) \
    $(wildcard include/config/ISA_DMA_API) \
    $(wildcard include/config/GAMEPORT) \
    $(wildcard include/config/SND_DEBUG_VERBOSE) \
  /home/kasumi/meizu-x8-linux/work/ksrc/include/sound/pcm.h \
    $(wildcard include/config/SND_PCM_OSS) \
    $(wildcard include/config/SND_VERBOSE_PROCFS) \
    $(wildcard include/config/SND_PCM_XRUN_DEBUG) \
    $(wildcard include/config/PPC) \
  /home/kasumi/meizu-x8-linux/work/ksrc/include/sound/asound.h \
  /home/kasumi/meizu-x8-linux/work/ksrc/include/uapi/sound/asound.h \
  /home/kasumi/meizu-x8-linux/work/ksrc/include/sound/memalloc.h \
    $(wildcard include/config/GENERIC_ALLOCATOR) \
    $(wildcard include/config/SND_DMA_SGBUF) \
    $(wildcard include/config/HAS_DMA) \
  /home/kasumi/meizu-x8-linux/work/ksrc/include/sound/minors.h \
  /home/kasumi/meizu-x8-linux/work/ksrc/include/linux/poll.h \
  /home/kasumi/meizu-x8-linux/work/ksrc/include/uapi/linux/poll.h \
  /home/kasumi/meizu-x8-linux/work/ksrc/arch/arm64/include/generated/uapi/asm/poll.h \
  /home/kasumi/meizu-x8-linux/work/ksrc/include/uapi/asm-generic/poll.h \
  /home/kasumi/meizu-x8-linux/work/ksrc/include/uapi/linux/eventpoll.h \
  /home/kasumi/meizu-x8-linux/work/ksrc/include/linux/pm_qos.h \
    $(wildcard include/config/CPU_IDLE) \
    $(wildcard include/config/PM_QOS_CPU_SYSTEM_WAKEUP) \
  /home/kasumi/meizu-x8-linux/work/ksrc/include/linux/plist.h \
    $(wildcard include/config/DEBUG_PLIST) \
  /home/kasumi/meizu-x8-linux/work/ksrc/include/sound/pcm_params.h \
  /home/kasumi/meizu-x8-linux/work/ksrc/include/sound/soc.h \
    $(wildcard include/config/SND_SOC_COMPRESS) \
    $(wildcard include/config/SND_SOC_AC97_BUS) \
    $(wildcard include/config/SND_SOC_TOPOLOGY) \
    $(wildcard include/config/DMI) \
  /home/kasumi/meizu-x8-linux/work/ksrc/include/sound/ac97_codec.h \
    $(wildcard include/config/SND_AC97_POWER_SAVE) \
  /home/kasumi/meizu-x8-linux/work/ksrc/include/sound/ac97/regs.h \
  /home/kasumi/meizu-x8-linux/work/ksrc/include/sound/control.h \
    $(wildcard include/config/SND_CTL_LED) \
  /home/kasumi/meizu-x8-linux/work/ksrc/include/sound/info.h \
    $(wildcard include/config/SND_PROC_FS) \
  /home/kasumi/meizu-x8-linux/work/ksrc/include/sound/compress_driver.h \
    $(wildcard include/config/SND_COMPRESS_ACCEL) \
  /home/kasumi/meizu-x8-linux/work/ksrc/include/uapi/sound/compress_offload.h \
  /home/kasumi/meizu-x8-linux/work/ksrc/include/uapi/sound/compress_params.h \
  /home/kasumi/meizu-x8-linux/work/ksrc/include/linux/platform_device.h \
    $(wildcard include/config/HIBERNATE_CALLBACKS) \
    $(wildcard include/config/SUPERH) \
  /home/kasumi/meizu-x8-linux/work/ksrc/include/linux/regmap.h \
    $(wildcard include/config/REGMAP) \
  /home/kasumi/meizu-x8-linux/work/ksrc/include/linux/delay.h \
  /home/kasumi/meizu-x8-linux/work/ksrc/arch/arm64/include/generated/asm/delay.h \
  /home/kasumi/meizu-x8-linux/work/ksrc/include/asm-generic/delay.h \
  /home/kasumi/meizu-x8-linux/work/ksrc/include/linux/iopoll.h \
  /home/kasumi/meizu-x8-linux/work/ksrc/include/sound/soc-dapm.h \
  /home/kasumi/meizu-x8-linux/work/ksrc/include/sound/soc-topology.h \
  /home/kasumi/meizu-x8-linux/work/ksrc/include/uapi/sound/asoc.h \
  /home/kasumi/meizu-x8-linux/work/ksrc/include/sound/soc-dpcm.h \
  /home/kasumi/meizu-x8-linux/work/ksrc/include/sound/soc-dai.h \
  /home/kasumi/meizu-x8-linux/work/ksrc/include/sound/soc-component.h \
  /home/kasumi/meizu-x8-linux/work/ksrc/include/sound/soc-card.h \
  /home/kasumi/meizu-x8-linux/work/ksrc/include/sound/soc-jack.h \
  /home/kasumi/meizu-x8-linux/work/ksrc/include/linux/firmware.h \
    $(wildcard include/config/FW_LOADER) \
    $(wildcard include/config/FW_UPLOAD) \
  /home/kasumi/meizu-x8-linux/work/ksrc/include/linux/debugfs.h \
  /home/kasumi/meizu-x8-linux/work/ksrc/include/generated/uapi/linux/version.h \
  /home/kasumi/meizu-x8-linux/work/ksrc/include/linux/input.h \
  /home/kasumi/meizu-x8-linux/work/ksrc/include/uapi/linux/input.h \
  /home/kasumi/meizu-x8-linux/work/ksrc/include/uapi/linux/input-event-codes.h \
  /home/kasumi/meizu-x8-linux/work/ksrc/include/linux/gpio/consumer.h \
    $(wildcard include/config/HTE) \
    $(wildcard include/config/GPIO_SYSFS) \
  /home/kasumi/meizu-x8-linux/work/ksrc/include/linux/gpio/defs.h \
  inc/config.h \
  /home/kasumi/meizu-x8-linux/work/ksrc/include/linux/crc32.h \
    $(wildcard include/config/CRC32_ARCH) \
  /home/kasumi/meizu-x8-linux/work/ksrc/include/linux/bitrev.h \
    $(wildcard include/config/HAVE_ARCH_BITREVERSE) \
  /home/kasumi/meizu-x8-linux/work/ksrc/arch/arm64/include/asm/bitrev.h \
  inc/tfa98xx.h \
  inc/tfa_device.h \
  inc/tfa_container.h \
  inc/tfa98xx_parameters.h \
  inc/tfa_service.h \
  inc/tfa.h \
  inc/tfa98xx_tfafieldnames.h \
  inc/tfa1_tfafieldnames.h \
  inc/tfa2_tfafieldnames_N1C.h \
  inc/tfa9887_tfafieldnames.h \
  inc/tfa9890_tfafieldnames.h \
  inc/tfa9891_tfafieldnames.h \
  inc/tfa9872_tfafieldnames.h \
  inc/tfa9912_tfafieldnames.h \
  inc/tfa9896_tfafieldnames.h \
  inc/tfa9873_tfafieldnames.h \
  inc/tfa9873_tfafieldnames_B0.h \
  inc/tfa9874_tfafieldnames.h \
  inc/tfa9878_tfafieldnames.h \
  inc/tfa9894_tfafieldnames.h \
  inc/tfa9894_tfafieldnames_N2.h \
  inc/tfa9875_tfafieldnames.h \
  inc/tfa9875_tfafieldnames_A1.h \

src/tfa98xx.o: $(deps_src/tfa98xx.o)

$(deps_src/tfa98xx.o):

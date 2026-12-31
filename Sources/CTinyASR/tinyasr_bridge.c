#include "tinyasr_bridge.h"

#include <dispatch/dispatch.h>
#include <sys/sysctl.h>
#include <time.h>

static void gcd_parallel_for(void *user, size_t n, tinyasr_task task, void *ctx) {
    (void)user;
    if (n == 0 || task == NULL) {
        return;
    }
    dispatch_apply_f(n, DISPATCH_APPLY_AUTO, ctx, task);
}

uint32_t tinyasr_macos_perf_cores(void) {
    int cores = 0;
    size_t len = sizeof(cores);
    if (sysctlbyname("hw.perflevel0.physicalcpu", &cores, &len, NULL, 0) != 0 || cores <= 0) {
        len = sizeof(cores);
        if (sysctlbyname("hw.physicalcpu", &cores, &len, NULL, 0) != 0 || cores <= 0) {
            cores = 2;
        }
    }
    if (cores < 1) {
        cores = 1;
    }
    if (cores > 8) {
        cores = 8;
    }
    return (uint32_t)cores;
}

void tinyasr_enable_gcd_parallel(tinyasr_models *m, uint32_t threads) {
    if (m == NULL) {
        return;
    }
    uint32_t t = threads > 0 ? threads : tinyasr_macos_perf_cores();
    if (t <= 1) {
        tinyasr_set_parallel_for(m, NULL, NULL, 1);
    } else {
        tinyasr_set_parallel_for(m, gcd_parallel_for, NULL, t);
    }
}

void tinylid_enable_gcd_parallel(TinylidModel *m, uint32_t threads) {
    if (m == NULL) {
        return;
    }
    uint32_t t = threads > 0 ? threads : tinyasr_macos_perf_cores();
    if (t <= 1) {
        tinylid_set_parallel_for(m, NULL, NULL, 1);
    } else {
        tinylid_set_parallel_for(m, gcd_parallel_for, NULL, t);
    }
}

double tinyasr_monotonic_clock(void) {
    return (double)clock_gettime_nsec_np(CLOCK_UPTIME_RAW) * 1e-9;
}

#ifndef TINYASR_BRIDGE_H
#define TINYASR_BRIDGE_H

#include <stdint.h>
#include "tinyasr.h"
#include "tinylid.h"

#ifdef __cplusplus
extern "C" {
#endif

/// Returns the number of Apple Silicon performance cores (falls back to physical CPU count), clamped to [1, 8].
uint32_t tinyasr_macos_perf_cores(void);

/// Configures GCD dispatch_apply_f parallel execution on performance cores for a tinyasr model.
void tinyasr_enable_gcd_parallel(tinyasr_models *m, uint32_t threads);

/// Configures GCD dispatch_apply_f parallel execution on performance cores for a tinylid model.
void tinylid_enable_gcd_parallel(TinylidModel *m, uint32_t threads);

/// Monotonic clock in seconds suitable for tinyasr_session_new's clock callback.
double tinyasr_monotonic_clock(void);

#ifdef __cplusplus
}
#endif

#endif

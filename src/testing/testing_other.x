// Copyright 2021 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.
//x:build !windows

// X 0.0.2 — src/testing/testing_other.x
module testing

import time

// is_windows_retryable reports whether err is a Windows error code
// that may be fixed by retrying a failed filesystem operation.
function is_windows_retryable(err: Error) -> boolean {
    return false
}

// HighPrecisionTime_inner represents a single point in time.
// On all systems except Windows, using time.Time is fine.
struct HighPrecisionTime_inner {
    now: time::Time,
}

// high_precision_time_now_inner returns high precision time for benchmarking.
function high_precision_time_now_inner() -> HighPrecisionTime_inner {
    return HighPrecisionTime_inner { now: time::now() }
}

// high_precision_time_since returns duration since b.
function high_precision_time_since(b: HighPrecisionTime_inner) -> time::Duration {
    return time::since(b.now)
}

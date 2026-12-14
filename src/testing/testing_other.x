// Copyright 2021 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.
//go:build !windows

// Translated from go1.27.5 src/testing/testing_other.go
module testing

import time

// is_windows_retryable reports whether err is a Windows error code
// that may be fixed by retrying a failed filesystem operation.
function is_windows_retryable(err: Error) -> boolean {
    return false
}

// HighPrecisionTime represents a single point in time.
// On all systems except Windows, using time.Time is fine.
struct HighPrecisionTime {
    now: time::Time,
}

// high_precision_time_now returns high precision time for benchmarking.
function high_precision_time_now() -> HighPrecisionTime {
    return HighPrecisionTime { now: time::now() }
}

// high_precision_time_since returns duration since b.
function high_precision_time_since(b: HighPrecisionTime) -> time::Duration {
    return time::since(b.now)
}

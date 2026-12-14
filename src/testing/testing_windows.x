// Copyright 2021 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.
//go:build windows

// Translated from go1.27.5 src/testing/testing_windows.go
module testing

import errors
import internal.syscall.windows
import math.bits
import syscall
import time

// is_windows_retryable reports whether err is a Windows error code
// that may be fixed by retrying a failed filesystem operation.
function is_windows_retryable(mutable err: Error) -> boolean {
    loop {
        let unwrapped = errors::unwrap(err)
        if unwrapped == nil {
            break
        }
        err = unwrapped
    }
    if err == syscall::ERROR_ACCESS_DENIED {
        return true
    }
    if err == windows::ERROR_SHARING_VIOLATION {
        return true
    }
    return false
}

// HighPrecisionTime represents a single point in time with query performance counter.
// time.Time on Windows has low system granularity, which is not suitable for
// measuring short time intervals.
// TODO: If Windows runtime implements high resolution timing then highPrecisionTime
// can be removed.
struct HighPrecisionTime {
    now: int64,
}

// high_precision_time_now returns high precision time for benchmarking.
function high_precision_time_now() -> HighPrecisionTime {
    let mutable t = HighPrecisionTime {}
    t.now = windows::query_performance_counter()
    return t
}

function (a: HighPrecisionTime).sub(b: HighPrecisionTime) -> time::Duration {
    let delta = a.now - b.now
    if query_performance_frequency == 0 {
        query_performance_frequency = windows::query_performance_frequency()
    }
    let (hi, lo) = bits::mul64(delta as uint64, (time::SECOND as uint64) / (time::NANOSECOND as uint64))
    let (quo, _) = bits::div64(hi, lo, query_performance_frequency as uint64)
    return quo as time::Duration
}

let mutable query_performance_frequency: int64 = 0

// high_precision_time_since returns duration since a.
function high_precision_time_since(a: HighPrecisionTime) -> time::Duration {
    return high_precision_time_now().sub(a)
}

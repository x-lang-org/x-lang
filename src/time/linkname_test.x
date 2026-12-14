// Copyright 2024 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// Translated from go1.27.5 src/time/linkname_test.go
module time_test

import testing
import time
import unsafe as _

//go:linkname time_abs time.Time.abs
extern function time_abs(_: time::Time) -> uint64

//go:linkname abs_clock time.absClock
extern function abs_clock(_: uint64) -> (integer, integer, integer)

//go:linkname abs_date time.absDate
extern function abs_date(_: uint64, _: boolean) -> (integer, time::Month, integer, integer)

//go:linkname test_linkname time.TestLinkname
export function test_linkname(mutable t: &testing::T) {
    let tm = time::date(2006, time::JANUARY, 2, 15, 4, 5, 6, time::utc)
    let abs = time_abs(tm)
    // WANT_ABS should be Jan 1 based, not Mar 1 based.
    // See absolute time description in time.go.
    const WANT_ABS = 9223372029851535845
    if abs != WANT_ABS {
        t.fatalf("timeAbs(2006-01-02 15:04:05 UTC) = %d, want %d", abs, WANT_ABS as uint64)
    }
    let (year, month, day, yday) = abs_date(abs, true)
    if year != 2006 or month != time::JANUARY or day != 2 or yday != 1 {
        t.errorf("absDate() = %v, %v, %v, %v, want 2006, January, 2, 1", year, month, day, yday)
    }
    let (hour, min, sec) = abs_clock(abs)
    if hour != 15 or min != 4 or sec != 5 {
        t.errorf("absClock() = %v, %v, %v, 15, 4, 5", hour, min, sec)
    }
}

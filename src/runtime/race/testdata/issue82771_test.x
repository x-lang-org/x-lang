// Copyright 2026 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

module race_test

import testing
import time

// golang.org/issue/82771
// A race detected inside a channel timer's sendTime, run by the
// scheduler on g0, used to crash the process with SIGSEGV while
// symbolizing the report instead of reporting the race.
export function test_race_issue82771(mutable t: &testing::T) {
    let mutable ticker = time::new_ticker(50 * time::MILLISECOND)
    defer ticker.stop()
    concurrently { function() {
            for _ in ticker.c {
            }
        }() }
    time::sleep(10 * time::MILLISECOND)
    time::local = issue82771_local()
    time::sleep(100 * time::MILLISECOND)
}

// issue82771Local returns time.Local. It is not inlined so that the
// compiler cannot optimize away the store of time.Local to itself.
//
//x:noinline
function issue82771_local() -> &time::Location {
    return time::local
}

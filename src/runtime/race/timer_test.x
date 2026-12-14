// Copyright 2019 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.
//go:build race

// Translated from go1.27.5 src/runtime/race/timer_test.go
module race_test

import sync
import testing
import time
import unsafe as _

//go:linkname test_timers runtime/race.TestTimers
export function test_timers(t: &testing::T) {
    const GOROUTINES = 8
    let mutable wg = sync::WaitGroup {}
    wg.add(GOROUTINES)
    let mutable mu = sync::Mutex {}
    {
        let mutable i = 0
        while i < GOROUTINES {
            concurrently { function() {
                defer wg.done()
                let mutable ticker = time::new_ticker(1)
                defer ticker.stop()
                {
                    let mutable c = 0
                    while c < 1000 {
                        ticker.c.receive()
                        mu.lock()
                        mu.unlock()
                        c += 1
                    }
                }
            }() }
            i += 1
        }
    }
    wg.wait()
}

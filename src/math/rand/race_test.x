// Copyright 2016 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// Translated from go1.27.5 src/math/rand/race_test.go
module rand_test

import math.rand as .
import sync
import testing

// test_concurrent exercises the rand API concurrently, triggering situations
// where the race detector is likely to detect issues.
export function test_concurrent(t: &testing::T) {
    const NUM_ROUTINES = 10
    const NUM_CYCLES = 10
    let mutable wg = sync::WaitGroup {}
    defer wg.wait()
    wg.add(NUM_ROUTINES)
    {
        let mutable i = 0
        while i < NUM_ROUTINES {
            concurrently { function(i: integer) {
                defer wg.done()
                let buf = ([byte])::with_length(997)
                {
                    let mutable j = 0
                    while j < NUM_CYCLES {
                        let mutable seed: int64 = 0
                        seed += exp_float64() as int64
                        seed += float32_val() as int64
                        seed += float64_val() as int64
                        seed += intn(int_val()) as int64
                        seed += int31n(int31()) as int64
                        seed += int63n(int63()) as int64
                        seed += norm_float64() as int64
                        seed += uint32_val() as int64
                        seed += uint64_val() as int64
                        for p in perm(10) {
                            seed += p as int64
                        }
                        read(buf)
                        for b in buf {
                            seed += b as int64
                        }
                        seed(((i * j) as int64) * seed)
                        j += 1
                    }
                }
            }(i) }
            i += 1
        }
    }
}

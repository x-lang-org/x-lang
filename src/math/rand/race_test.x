// Copyright 2016 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// X 0.0.2 — src/math/rand/race_test.x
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
                        let mutable seed_1: int64 = 0
                        seed_1 += exp_float64() as int64
                        seed_1 += float32_val() as int64
                        seed_1 += float64_val() as int64
                        seed_1 += intn(int_val()) as int64
                        seed_1 += int31n(int31()) as int64
                        seed_1 += int63n(int63()) as int64
                        seed_1 += norm_float64() as int64
                        seed_1 += uint32_val() as int64
                        seed_1 += uint64_val() as int64
                        for p in perm(10) {
                            seed_1 += p as int64
                        }
                        read(buf)
                        for b in buf {
                            seed_1 += b as int64
                        }
                        seed(((i * j) as int64) * seed_1)
                        j += 1
                    }
                }
            }(i) }
            i += 1
        }
    }
}

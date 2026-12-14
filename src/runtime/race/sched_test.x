// Copyright 2015 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.
//go:build race

// Translated from go1.27.5 src/runtime/race/sched_test.go
module race_test

import fmt
import runtime
import slices
import strings
import testing
import unsafe as _

//go:linkname test_random_scheduling runtime/race.TestRandomScheduling
export function test_random_scheduling(mutable t: &testing::T) {
    defer runtime::gomaxprocs(runtime::gomaxprocs(1))
    const N = 10
    let mutable out = ([[integer]])::with_length(N)
    {
        let mutable i = 0
        while i < N {
            let c = Channel<integer>::new(N)
            {
                let mutable j = 0
                while j < N {
                    concurrently { function(j: integer) {
                        c.send(j)
                    }(j) }
                    j += 1
                }
            }
            let mutable row = ([integer])::with_length(N)
            {
                let mutable j = 0
                while j < N {
                    row[j] = c.receive()
                    j += 1
                }
            }
            out[i] = row
            i += 1
        }
    }
    {
        let mutable i = 0
        while i < N {
            if not slices::equal(out[0], out[i]) {
                return
            }
            i += 1
        }
    }
    let mutable buf = strings::Builder {}
    {
        let mutable i = 0
        while i < N {
            fmt::fprintf(&buf, "%v\n", out[i])
            i += 1
        }
    }
    t.fatalf("consistent goroutine execution order:\n%v", buf.string())
}

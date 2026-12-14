// Copyright 2024 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// Translated from go1.27.5 src/runtime/trace2map_test.go
module runtime_test

import runtime as .
import strconv
import sync
import testing
import unsafe as _

//go:linkname test_trace_map runtime.TestTraceMap
export function test_trace_map(mutable t: &testing::T) {
    let m: TraceMap = any::zero()
    for _ in 0..<3 {
        let d = ([string; 6]) { "a", "b", "aa", "ab", "ba", "bb" }
        for (i, s) in d {
            let (id, inserted) = m.put_string(s)
            if not inserted {
                t.errorf("expected to have inserted string %q, but did not", s)
            }
            if id != (i + 1) as uint64 {
                t.errorf("expected string %q to have ID %d, but got %d instead", s, i + 1, id)
            }
        }
        for (i, s) in d {
            let (id, inserted) = m.put_string(s)
            if inserted {
                t.errorf("inserted string %q, but expected to have not done so", s)
            }
            if id != (i + 1) as uint64 {
                t.errorf("expected string %q to have ID %d, but got %d instead", s, i + 1, id)
            }
        }
        m.reset()
    }
}

//go:linkname test_trace_map_concurrent runtime.TestTraceMapConcurrent
export function test_trace_map_concurrent(mutable t: &testing::T) {
    let m: TraceMap = any::zero()
    let mutable wg = sync::WaitGroup {}
    for i in 0..<3 {
        wg.add(1)
        concurrently { function(i: integer) {
            defer wg.done()
            let si = strconv::itoa(i)
            let d = ([string; 6]) { "a" + si, "b" + si, "aa" + si, "ab" + si, "ba" + si, "bb" + si }
            let mutable ids = ([uint64])::with_capacity(d.length())
            for s in d {
                let (id, inserted) = m.put_string(s)
                if not inserted {
                    t.errorf("expected to have inserted string %q, but did not", s)
                }
                ids = ids.appending(id)
            }
            for (i, s) in d {
                let (id, inserted) = m.put_string(s)
                if inserted {
                    t.errorf("inserted string %q, but expected to have not done so", s)
                }
                if id != ids[i] {
                    t.errorf("expected string %q to have ID %d, but got %d instead", s, ids[i], id)
                }
            }
        }(i) }
    }
    wg.wait()
    m.reset()
}

// Copyright 2024 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// X 0.0.3 — src/runtime/trace2map_test.x
module runtime_test

import runtime as .
import strconv
import sync
import testing
import runtime as runtime_pkg

export function test_trace_map(mutable t: &testing::T) {
    let mutable m: TraceMap = runtime_pkg::TraceMap {}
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

export function test_trace_map_concurrent(mutable t: &testing::T) {
    let mutable m: TraceMap = runtime_pkg::TraceMap {}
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

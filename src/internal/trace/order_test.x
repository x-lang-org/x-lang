// Copyright 2023 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// Translated from go1.27.5 src/internal/trace/order_test.go
module trace

import testing

export function test_queue(mutable t: &testing::T) {
    let mutable q = Queue<integer> {}
    let check = function(name: string, exp: [integer]) {
        for v in exp {
            q.push(v)
        }
        for (i, want) in exp {
            {
                let (got, ok) = q.pop()
                if not ok {
                    t.common.fatalf("check %q: expected to be able to pop after %d pops", name, i + 1)
                } else if got != want {
                    t.common.fatalf("check %q: expected value %d after on pop %d, got %d", name, want, i + 1, got)
                }
            }
        }
        {
            let (_, ok) = q.pop()
            if ok {
                t.common.fatalf("check %q: did not expect to be able to pop more values", name)
            }
        }
        {
            let (_, ok) = q.pop()
            if ok {
                t.common.fatalf("check %q: did not expect to be able to pop more values a second time", name)
            }
        }
    }
    check("one element", [4])
    check("two elements", [64, 12])
    check("six elements", [55, 16423, 2352, 644, 12874, 9372])
    check("one element again", [7])
    check("two elements again", [77, 6336])
}

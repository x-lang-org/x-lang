// Copyright 2021 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// Translated from go1.27.5 src/internal/fuzz/queue_test.go
module fuzz

import testing

export function test_queue(mutable t: &testing::T) {
    let mutable q = Queue {}
    {
        let n = q.len
        if n != 0 {
            t.common.fatalf("empty queue has len %d; want 0", n)
        }
    }
    {
        let n = q.cap()
        if n != 0 {
            t.common.fatalf("empty queue has cap %d; want 0", n)
        }
    }
    let n_1 = 32
    {
        let mutable i = 0
        while i < n_1 {
            q.enqueue(i)
            {
                let n = q.len
                if n != i + 1 {
                    t.common.fatalf("after adding %d elements, queue has len %d", i, n)
                }
            }
            {
                let (v, ok) = q.peek()
                if not ok {
                    t.common.fatalf("couldn't peek after adding %d elements", i)
                } else if assert_as<integer>(v) != 0 {
                    t.common.fatalf("after adding %d elements, peek is %d; want 0", i, v)
                }
            }
            i += 1
        }
    }
    let mutable want = 0
    for r in [1, 2, 3, 5, 8, 13, 21] {
        let mutable s = ([integer])::with_capacity(r)
        {
            let mutable i = 0
            while i < r {
                {
                    let (got, ok) = q.dequeue()
                    if not ok {
                        t.common.fatalf("after removing %d of %d elements, could not dequeue", i + 1, r)
                    } else if got != want {
                        t.common.fatalf("after removing %d of %d elements, got %d; want %d", i + 1, r, got, want)
                    } else {
                        s = s.appending(assert_as<integer>(got))
                    }
                }
                want = (want + 1) % n_1
                {
                    let n = q.len
                    if n != n_1 - i - 1 {
                        t.common.fatalf("after removing %d of %d elements, len is %d; want %d", i + 1, r, n, n_1 - i - 1)
                    }
                }
                i += 1
            }
        }
        for (i, v) in s {
            q.enqueue(v)
            {
                let n = q.len
                if n != n_1 - r + i + 1 {
                    t.common.fatalf("after adding back %d of %d elements, len is %d; want %d", i + 1, r, n, n - r + i + 1)
                }
            }
        }
    }
}

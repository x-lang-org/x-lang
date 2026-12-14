// Copyright 2020 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// Translated from go1.27.5 src/cmd/link/internal/ld/heap_test.go
module ld

import cmd.link.internal.loader
import testing

export function test_heap(mutable t: &testing::T) {
    let tests: [[loader::Sym]] = [[10, 20, 30, 40, 50, 60, 70, 80, 90, 100], [100, 90, 80, 70, 60, 50, 40, 30, 20, 10], [30, 50, 80, 20, 60, 70, 10, 100, 90, 40]]
    for s in tests {
        let mutable h = []
        for i in s {
            h.push(i)
            if not verify(&h, 0) {
                t.common.errorf("heap invariant violated: %v", h)
            }
        }
        {
            let mutable j = 0
            while j < s.length() {
                let x = h.pop()
                if not verify(&h, 0) {
                    t.common.errorf("heap invariant violated: %v", h)
                }
                {
                    let want = ((j + 1) * 10) as loader::Sym
                    if x != want {
                        t.common.errorf("pop returns wrong element: want %d, got %d", want, x)
                    }
                }
                j += 1
            }
        }
        if not h.empty() {
            t.common.errorf("heap is not empty after all pops")
        }
    }
    for s in tests {
        let mutable h = []
        {
            let mutable i = 0
            while i < s.length() / 2 {
                h.push(s[2 * i])
                if not verify(&h, 0) {
                    t.common.errorf("heap invariant violated: %v", h)
                }
                h.push(s[2 * i + 1])
                if not verify(&h, 0) {
                    t.common.errorf("heap invariant violated: %v", h)
                }
                h.pop()
                if not verify(&h, 0) {
                    t.common.errorf("heap invariant violated: %v", h)
                }
                i += 1
            }
        }
        while not h.empty() {
            h.pop()
            if not verify(&h, 0) {
                t.common.errorf("heap invariant violated: %v", h)
            }
        }
    }
}

// recursively verify heap-ness, starting at element i.
function verify(h: &Heap, i: integer) -> boolean {
    let n = (*h).length()
    let c1 = 2 * i + 1
    let c2 = 2 * i + 2
    if c1 < n {
        if (*h)[c1] < (*h)[i] {
            return false
        }
        if not verify(h, c1) {
            return false
        }
    }
    if c2 < n {
        if (*h)[c2] < (*h)[i] {
            return false
        }
        if not verify(h, c2) {
            return false
        }
    }
    return true
}

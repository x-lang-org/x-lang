// Copyright 2009 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// Translated from go1.27.5 src/container/heap/heap_test.go
module heap

import math.rand
import testing

type MyHeap = [integer]

export function (h: &MyHeap).less(i: integer, j: integer) -> boolean {
    return (*h)[i] < (*h)[j]
}

export function (mutable h: &MyHeap).swap(i: integer, j: integer) {
    ((*h)[i], (*h)[j]) = ((*h)[j], (*h)[i])
}

export function (h: &MyHeap).len() -> integer {
    return (*h).length()
}

export function (mutable h: &MyHeap).pop() -> any {
    let mutable v: any = nil
    (*h, v) = ((*h)[..<h.len() - 1], (*h)[h.len() - 1])
    return v
}

export function (mutable h: &MyHeap).push(v: any) {
    *h = (*h).appending(assert_as<integer>(v))
}

function (mutable h: MyHeap).verify(mutable t: &testing::T, i: integer) {
    t.common.helper()
    let n = h.len()
    let j1 = 2 * i + 1
    let j2 = 2 * i + 2
    if j1 < n {
        if h.less(j1, i) {
            t.common.errorf("heap invariant invalidated [%d] = %d > [%d] = %d", i, h[i], j1, h[j1])
            return
        }
        h.verify(t, j1)
    }
    if j2 < n {
        if h.less(j2, i) {
            t.common.errorf("heap invariant invalidated [%d] = %d > [%d] = %d", i, h[i], j1, h[j2])
            return
        }
        h.verify(t, j2)
    }
}

export function test_init0(mutable t: &testing::T) {
    let mutable h = &MyHeap::zero()
    {
        let mutable i = 20
        while i > 0 {
            h.push(0)
            i -= 1
        }
    }
    init(h)
    h.verify(t, 0)
    {
        let mutable i = 1
        while h.len() > 0 {
            let x = assert_as<integer>(pop(h))
            h.verify(t, 0)
            if x != 0 {
                t.common.errorf("%d.th pop got %d; want %d", i, x, 0)
            }
            i += 1
        }
    }
}

export function test_init1(mutable t: &testing::T) {
    let mutable h = &MyHeap::zero()
    {
        let mutable i = 20
        while i > 0 {
            h.push(i)
            i -= 1
        }
    }
    init(h)
    h.verify(t, 0)
    {
        let mutable i = 1
        while h.len() > 0 {
            let x = assert_as<integer>(pop(h))
            h.verify(t, 0)
            if x != i {
                t.common.errorf("%d.th pop got %d; want %d", i, x, i)
            }
            i += 1
        }
    }
}

export function test(mutable t: &testing::T) {
    let mutable h = &MyHeap::zero()
    h.verify(t, 0)
    {
        let mutable i = 20
        while i > 10 {
            h.push(i)
            i -= 1
        }
    }
    init(h)
    h.verify(t, 0)
    {
        let mutable i = 10
        while i > 0 {
            push(h, i)
            h.verify(t, 0)
            i -= 1
        }
    }
    {
        let mutable i = 1
        while h.len() > 0 {
            let x = assert_as<integer>(pop(h))
            if i < 20 {
                push(h, 20 + i)
            }
            h.verify(t, 0)
            if x != i {
                t.common.errorf("%d.th pop got %d; want %d", i, x, i)
            }
            i += 1
        }
    }
}

export function test_remove0(mutable t: &testing::T) {
    let mutable h = &MyHeap::zero()
    {
        let mutable i = 0
        while i < 10 {
            h.push(i)
            i += 1
        }
    }
    h.verify(t, 0)
    while h.len() > 0 {
        let i = h.len() - 1
        let x = assert_as<integer>(remove(h, i))
        if x != i {
            t.common.errorf("Remove(%d) got %d; want %d", i, x, i)
        }
        h.verify(t, 0)
    }
}

export function test_remove1(mutable t: &testing::T) {
    let mutable h = &MyHeap::zero()
    {
        let mutable i = 0
        while i < 10 {
            h.push(i)
            i += 1
        }
    }
    h.verify(t, 0)
    {
        let mutable i = 0
        while h.len() > 0 {
            let x = assert_as<integer>(remove(h, 0))
            if x != i {
                t.common.errorf("Remove(0) got %d; want %d", x, i)
            }
            h.verify(t, 0)
            i += 1
        }
    }
}

export function test_remove2(mutable t: &testing::T) {
    let n = 10
    let mutable h = &MyHeap::zero()
    {
        let mutable i = 0
        while i < n {
            h.push(i)
            i += 1
        }
    }
    h.verify(t, 0)
    let mutable m = ({integer: boolean})::new()
    while h.len() > 0 {
        m[assert_as<integer>(remove(h, (h.len() - 1) / 2))] = true
        h.verify(t, 0)
    }
    if m.length() != n {
        t.common.errorf("len(m) = %d; want %d", m.length(), n)
    }
    {
        let mutable i = 0
        while i < m.length() {
            if not m[i] {
                t.common.errorf("m[%d] doesn't exist", i)
            }
            i += 1
        }
    }
}

export function benchmark_dup(b: &testing::B) {
    const N = 10000
    let mutable h = MyHeap::with_capacity(N)
    {
        let mutable i = 0
        while i < b.n {
            {
                let mutable j = 0
                while j < N {
                    push(&h, 0)
                    j += 1
                }
            }
            while h.len() > 0 {
                pop(&h)
            }
            i += 1
        }
    }
}

export function test_fix(mutable t: &testing::T) {
    let mutable h = &MyHeap::zero()
    h.verify(t, 0)
    {
        let mutable i = 200
        while i > 0 {
            push(h, i)
            i -= 10
        }
    }
    h.verify(t, 0)
    if (*h)[0] != 10 {
        t.common.fatalf("Expected head to be 10, was %d", (*h)[0])
    }
    (*h)[0] = 210
    fix(h, 0)
    h.verify(t, 0)
    {
        let mutable i = 100
        while i > 0 {
            let elem = rand::intn(h.len())
            if i & 1 == 0 {
                (*h)[elem] *= 2
            } else {
                (*h)[elem] /= 2
            }
            fix(h, elem)
            h.verify(t, 0)
            i -= 1
        }
    }
}

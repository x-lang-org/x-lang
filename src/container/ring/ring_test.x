// Copyright 2009 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// Translated from go1.27.5 src/container/ring/ring_test.go
module ring

import fmt
import testing

// For debugging - keep around.
function dump(mutable r: &Ring) {
    if r == nil {
        fmt::println("empty")
        return
    }
    let mutable i = 0
    let n = r.len()
    {
        let mutable p = r
        while i < n {
            fmt::printf("%4d: %p = {<- %p | %p ->}\n", i, p, p.prev_field, p.next_field)
            i += 1
            p = p.next_field
        }
    }
    fmt::println()
}

function verify(mutable t: &testing::T, mutable r: &Ring, n_1: integer, sum: integer) {
    let mutable n = r.len()
    if n != n_1 {
        t.common.errorf("r.Len() == %d; expected %d", n, n_1)
    }
    n = 0
    let mutable s = 0
    r.do(function(p: any) {
        n += 1
        if p != nil {
            s += assert_as<integer>(p)
        }
    })
    if n != n_1 {
        t.common.errorf("number of forward iterations == %d; expected %d", n, n_1)
    }
    if sum >= 0 and s != sum {
        t.common.errorf("forward ring sum = %d; expected %d", s, sum)
    }
    if r == nil {
        return
    }
    if r.next_field != nil {
        let mutable p: &Ring = nil
        {
            let mutable q = r
            while p == nil or q != r {
                if p != nil and p != q.prev_field {
                    t.common.errorf("prev = %p, expected q.prev = %p\n", p, q.prev_field)
                }
                p = q
                q = q.next_field
            }
        }
        if p != r.prev_field {
            t.common.errorf("prev = %p, expected r.prev = %p\n", p, r.prev_field)
        }
    }
    if r.next() != r.next_field {
        t.common.errorf("r.Next() != r.next")
    }
    if r.prev() != r.prev_field {
        t.common.errorf("r.Prev() != r.prev")
    }
    if r.move(0) != r {
        t.common.errorf("r.Move(0) != r")
    }
    if r.move(n_1) != r {
        t.common.errorf("r.Move(%d) != r", n_1)
    }
    if r.move(-n_1) != r {
        t.common.errorf("r.Move(%d) != r", -n_1)
    }
    {
        let mutable i = 0
        while i < 10 {
            let ni = n_1 + i
            let mi = ni % n_1
            if r.move(ni) != r.move(mi) {
                t.common.errorf("r.Move(%d) != r.Move(%d)", ni, mi)
            }
            if r.move(-ni) != r.move(-mi) {
                t.common.errorf("r.Move(%d) != r.Move(%d)", -ni, -mi)
            }
            i += 1
        }
    }
}

export function test_corner_cases(t: &testing::T) {
    let r0: &Ring = nil
    let mutable r1 = Ring {}
    verify(t, r0, 0, 0)
    verify(t, &r1, 1, 0)
    r1.link(r0)
    verify(t, r0, 0, 0)
    verify(t, &r1, 1, 0)
    r1.link(r0)
    verify(t, r0, 0, 0)
    verify(t, &r1, 1, 0)
    r1.unlink(0)
    verify(t, &r1, 1, 0)
}

function make_n(n: integer) -> &Ring {
    let mutable r = new(n)
    {
        let mutable i = 1
        while i <= n {
            r.value = i
            r = r.next()
            i += 1
        }
    }
    return r
}

function sum_n(n: integer) -> integer {
    return (n * n + n) / 2
}

export function test_new(t: &testing::T) {
    {
        let mutable i = 0
        while i < 10 {
            let r = new(i)
            verify(t, r, i, -1)
            i += 1
        }
    }
    {
        let mutable i = 0
        while i < 10 {
            let r = make_n(i)
            verify(t, r, i, sum_n(i))
            i += 1
        }
    }
}

export function test_link1(mutable t: &testing::T) {
    let mutable r1a = make_n(1)
    let mutable r1b = Ring {}
    let mutable r2a = r1a.link(&r1b)
    verify(t, r2a, 2, 1)
    if r2a != r1a {
        t.common.errorf("a) 2-element link failed")
    }
    let mutable r2b = r2a.link(r2a.next())
    verify(t, r2b, 2, 1)
    if r2b != r2a.next() {
        t.common.errorf("b) 2-element link failed")
    }
    let r1c = r2b.link(r2b)
    verify(t, r1c, 1, 1)
    verify(t, r2b, 1, 0)
}

export function test_link2(t: &testing::T) {
    let r0: &Ring = nil
    let mutable r1a = &Ring { value: 42 }
    let r1b = &Ring { value: 77 }
    let mutable r10 = make_n(10)
    r1a.link(r0)
    verify(t, r1a, 1, 42)
    r1a.link(r1b)
    verify(t, r1a, 2, 42 + 77)
    r10.link(r0)
    verify(t, r10, 10, sum_n(10))
    r10.link(r1a)
    verify(t, r10, 12, sum_n(10) + 42 + 77)
}

export function test_link3(t: &testing::T) {
    let mutable r = Ring {}
    let mutable n = 1
    {
        let mutable i = 1
        while i < 10 {
            n += i
            verify(t, r.link(new(i)), n, -1)
            i += 1
        }
    }
}

export function test_unlink(t: &testing::T) {
    let mutable r10 = make_n(10)
    let s10 = r10.move(6)
    let sum10 = sum_n(10)
    verify(t, r10, 10, sum10)
    verify(t, s10, 10, sum10)
    let r0 = r10.unlink(0)
    verify(t, r0, 0, 0)
    let r1 = r10.unlink(1)
    verify(t, r1, 1, 2)
    verify(t, r10, 9, sum10 - 2)
    let r9 = r10.unlink(9)
    verify(t, r9, 9, sum10 - 2)
    verify(t, r10, 9, sum10 - 2)
}

export function test_link_unlink(t: &testing::T) {
    {
        let mutable i = 1
        while i < 4 {
            let mutable ri = new(i)
            {
                let mutable j = 0
                while j < i {
                    let rj = ri.unlink(j)
                    verify(t, rj, j, -1)
                    verify(t, ri, i - j, -1)
                    ri.link(rj)
                    verify(t, ri, i, -1)
                    j += 1
                }
            }
            i += 1
        }
    }
}

// Test that calling Move() on an empty Ring initializes it.
export function test_move_empty_ring(t: &testing::T) {
    let mutable r = Ring {}
    r.move(1)
    verify(t, &r, 1, 0)
}

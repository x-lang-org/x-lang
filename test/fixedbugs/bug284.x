// errorcheck
// Copyright 2010 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.
// Test cases for revised conversion rules.

// X 0.0.1 — test/fixedbugs/bug284.x
module main

function main() {
    type NewInt = integer
    let mutable i0 = 0
    let mutable i1: integer = 1
    let mutable i2: NewInt = 1
    i0 = i0
    i0 = i1
    i0 = i2 as integer
    i1 = i0
    i1 = i1
    i1 = i2 as integer
    i2 = i0 as NewInt
    i2 = i1 as NewInt
    i2 = i2
    type A1 = [integer; 3]
    type A2 = [NewInt; 3]
    let mutable a0: [integer; 3] = ([integer; 3])::zero()
    let mutable a1: A1 = A1::zero()
    let mutable a2: A2 = A2::zero()
    a0 = a0
    a0 = a1
    a0 = a2 as [integer; 3]
    a1 = a0
    a1 = a1
    a1 = a2 as A1
    a2 = a0 as A2
    a2 = a1 as A2
    a2 = a2
    struct S1 {
        x: integer,
    }
    struct S2 {
        x: NewInt,
    }
    let mutable s0 = struct { x: integer } {}
    let mutable s1 = S1 {}
    let mutable s2 = S2 {}
    s0 = s0
    s0 = s1
    s0 = s2 as struct { x: integer }
    s1 = s0
    s1 = s1
    s1 = s2 as S1
    s2 = s0 as S2
    s2 = s1 as S2
    s2 = s2
    type P1 = &integer
    type P2 = &NewInt
    let mutable p0: &integer = nil
    let mutable p1: P1 = nil
    let mutable p2: P2 = nil
    p0 = p0
    p0 = p1
    p0 = p2 as &integer
    p1 = p0
    p1 = p1
    p1 = p2 as P1
    p2 = p0 as P2
    p2 = p1 as P2
    p2 = p2
    type Q1 = &struct { x: integer }
    type Q2 = &S1
    let mutable q0: &struct { x: integer } = nil
    let mutable q1: Q1 = nil
    let mutable q2: Q2 = nil
    let ps1: &S1 = nil
    q0 = q0
    q0 = q1
    q0 = ps1 as &struct { x: integer }
    q0 = q2 as &struct { x: integer }
    q1 = q0
    q1 = q1
    q1 = q2 as Q1
    q2 = q0 as &S1
    q2 = q1 as Q2
    q2 = q2
    type F1 = (NewInt) -> integer
    type F2 = (integer) -> NewInt
    let mutable f0: (NewInt) -> integer = nil
    let mutable f1: F1 = nil
    let mutable f2: F2 = nil
    f0 = f0
    f0 = f1
    f0 = f2 as (NewInt) -> integer
    f1 = f0
    f1 = f1
    f1 = f2 as F1
    f2 = f0 as F2
    f2 = f1 as F2
    f2 = f2
    interface X1 {
        private function f() -> integer
    }
    interface X2 {
        private function f() -> NewInt
    }
    let mutable x0: interface { private function f() -> integer } = nil
    let mutable x1: X1 = nil
    let mutable x2: X2 = nil
    x0 = x0
    x0 = x1
    x0 = x2 as interface { private function f() -> integer }
    x1 = x0
    x1 = x1
    x1 = x2 as X1
    x2 = x0 as X2
    x2 = x1 as X2
    x2 = x2
    type L1 = [integer]
    type L2 = [NewInt]
    let mutable l0: [integer] = nil
    let mutable l1: L1 = nil
    let mutable l2: L2 = nil
    l0 = l0
    l0 = l1
    l0 = l2 as [integer]
    l1 = l0
    l1 = l1
    l1 = l2 as L1
    l2 = l0 as L2
    l2 = l1 as L2
    l2 = l2
    type M1 = {string: integer}
    type M2 = {string: NewInt}
    let mutable m0: [integer] = nil
    let mutable m1: L1 = nil
    let mutable m2: L2 = nil
    m0 = m0
    m0 = m1
    m0 = m2 as [integer]
    m1 = m0
    m1 = m1
    m1 = m2 as L1
    m2 = m0 as L2
    m2 = m1 as L2
    m2 = m2
    type C1 = Channel<integer>
    type C2 = Channel<NewInt>
    let mutable c0: Channel<integer> = nil
    let mutable c1: C1 = nil
    let mutable c2: C2 = nil
    c0 = c0
    c0 = c1
    c0 = c2 as Channel<integer>
    c1 = c0
    c1 = c1
    c1 = c2 as C1
    c2 = c0 as C2
    c2 = c1 as C2
    c2 = c2
    // internal compiler error (6g and gccgo)
    interface T {}
    17
    _ = 17 as T
}

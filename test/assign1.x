// errorcheck
// Copyright 2009 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.
// Verify assignment rules are enforced by the compiler.
// Does not compile.

// X 0.0.1 — test/assign1.x
module main

export type A = [integer; 10]

export type B = [integer]

export type C = Channel<integer>

export type F = () -> integer

export interface I {
    private function m() -> integer
}

export type M = {integer: integer}

export type P = &integer

export struct S {
    export x: integer,
}

export type A1 = [integer; 10]

export type B1 = [integer]

export type C1 = Channel<integer>

export type F1 = () -> integer

export interface I1 {
    private function m() -> integer
}

export type M1 = {integer: integer}

export type P1 = &integer

export struct S1 {
    export x: integer,
}

let mutable a0: [integer; 10]

let mutable b0: [integer]

let mutable c0: Channel<integer>

let mutable f0: () -> integer

let mutable i0: interface { private function m() -> integer }

let mutable m0: {integer: integer}

let mutable p0: &integer

let mutable s0: struct { export x: integer }

let mutable a: A

let mutable b: B

let mutable c: C

let mutable f: F

let mutable i: I

let mutable m: M

let mutable p: P

let mutable s: S

let mutable a1: A1

let mutable b1: B1

let mutable c1: C1

let mutable f1: F1

let mutable i1: I1

let mutable m1: M1

let mutable p1: P1

let mutable s1: S1

let mutable pa0: &[integer; 10]

let mutable pb0: &[integer]

let mutable pc0: &Channel<integer>

let mutable pf0: &() -> integer

let mutable pi0: &interface { private function m() -> integer }

let mutable pm0: &{integer: integer}

let mutable pp0: &&integer

let mutable ps0: &struct { export x: integer }

let mutable pa: &A

let mutable pb: &B

let mutable pc: &C

let mutable pf: &F

let mutable pi: &I

let mutable pm: &M

let mutable pp: &P

let mutable ps: &S

let mutable pa1: &A1

let mutable pb1: &B1

let mutable pc1: &C1

let mutable pf1: &F1

let mutable pi1: &I1

let mutable pm1: &M1

let mutable pp1: &P1

let mutable ps1: &S1

function main() {
    a0 = a
    a0 = a1
    a = a0
    a = a1
    a1 = a0
    a1 = a
    b0 = b
    b0 = b1
    b = b0
    b = b1
    b1 = b0
    b1 = b
    c0 = c
    c0 = c1
    c = c0
    c = c1
    c1 = c0
    c1 = c
    f0 = f
    f0 = f1
    f = f0
    f = f1
    f1 = f0
    f1 = f
    i0 = i
    i0 = i1
    i = i0
    i = i1
    i1 = i0
    i1 = i
    m0 = m
    m0 = m1
    m = m0
    m = m1
    m1 = m0
    m1 = m
    p0 = p
    p0 = p1
    p = p0
    p = p1
    p1 = p0
    p1 = p
    s0 = s
    s0 = s1
    s = s0
    s = s1
    s1 = s0
    s1 = s
    pa0 = pa
    pa0 = pa1
    pa = pa0
    pa = pa1
    pa1 = pa0
    pa1 = pa
    pb0 = pb
    pb0 = pb1
    pb = pb0
    pb = pb1
    pb1 = pb0
    pb1 = pb
    pc0 = pc
    pc0 = pc1
    pc = pc0
    pc = pc1
    pc1 = pc0
    pc1 = pc
    pf0 = pf
    pf0 = pf1
    pf = pf0
    pf = pf1
    pf1 = pf0
    pf1 = pf
    pi0 = pi
    pi0 = pi1
    pi = pi0
    pi = pi1
    pi1 = pi0
    pi1 = pi
    pm0 = pm
    pm0 = pm1
    pm = pm0
    pm = pm1
    pm1 = pm0
    pm1 = pm
    pp0 = pp
    pp0 = pp1
    pp = pp0
    pp = pp1
    pp1 = pp0
    pp1 = pp
    ps0 = ps
    ps0 = ps1
    ps = ps0
    ps = ps1
    ps1 = ps0
    ps1 = ps
    a0 = a as [integer; 10]
    a0 = a1 as [integer; 10]
    a = a0 as A
    a = a1 as A
    a1 = a0 as A1
    a1 = a as A1
    b0 = b as [integer]
    b0 = b1 as [integer]
    b = b0 as B
    b = b1 as B
    b1 = b0 as B1
    b1 = b as B1
    c0 = c as Channel<integer>
    c0 = c1 as Channel<integer>
    c = c0 as C
    c = c1 as C
    c1 = c0 as C1
    c1 = c as C1
    f0 = f as () -> integer
    f0 = f1 as () -> integer
    f = f0 as F
    f = f1 as F
    f1 = f0 as F1
    f1 = f as F1
    i0 = i as interface { private function m() -> integer }
    i0 = i1 as interface { private function m() -> integer }
    i = i0 as I
    i = i1 as I
    i1 = i0 as I1
    i1 = i as I1
    m0 = m as {integer: integer}
    m0 = m1 as {integer: integer}
    m = m0 as M
    m = m1 as M
    m1 = m0 as M1
    m1 = m as M1
    p0 = p as &integer
    p0 = p1 as &integer
    p = p0 as P
    p = p1 as P
    p1 = p0 as P1
    p1 = p as P1
    s0 = s as struct { export x: integer }
    s0 = s1 as struct { export x: integer }
    s = s0 as S
    s = s1 as S
    s1 = s0 as S1
    s1 = s as S1
    pa0 = pa as &[integer; 10]
    pa0 = pa1 as &[integer; 10]
    pa = pa0 as &A
    pa = pa1 as &A
    pa1 = pa0 as &A1
    pa1 = pa as &A1
    pb0 = pb as &[integer]
    pb0 = pb1 as &[integer]
    pb = pb0 as &B
    pb = pb1 as &B
    pb1 = pb0 as &B1
    pb1 = pb as &B1
    pc0 = pc as &Channel<integer>
    pc0 = pc1 as &Channel<integer>
    pc = pc0 as &C
    pc = pc1 as &C
    pc1 = pc0 as &C1
    pc1 = pc as &C1
    pf0 = pf as &() -> integer
    pf0 = pf1 as &() -> integer
    pf = pf0 as &F
    pf = pf1 as &F
    pf1 = pf0 as &F1
    pf1 = pf as &F1
    pi0 = pi as &interface { private function m() -> integer }
    pi0 = pi1 as &interface { private function m() -> integer }
    pi = pi0 as &I
    pi = pi1 as &I
    pi1 = pi0 as &I1
    pi1 = pi as &I1
    pm0 = pm as &{integer: integer}
    pm0 = pm1 as &{integer: integer}
    pm = pm0 as &M
    pm = pm1 as &M
    pm1 = pm0 as &M1
    pm1 = pm as &M1
    pp0 = pp as &&integer
    pp0 = pp1 as &&integer
    pp = pp0 as &P
    pp = pp1 as &P
    pp1 = pp0 as &P1
    pp1 = pp as &P1
    ps0 = ps as &struct { export x: integer }
    ps0 = ps1 as &struct { export x: integer }
    ps = ps0 as &S
    ps = ps1 as &S
    ps1 = ps0 as &S1
    ps1 = ps as &S1
}

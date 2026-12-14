// errorcheck
// Copyright 2014 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.
// Issue 9017: Method selector shouldn't automatically dereference a named pointer type.

// X 0.0.1 — test/fixedbugs/issue9017.x
module main

export struct T {
    x: integer,
}

function (T).m_t() {
}

export struct S {
    export t: T,
}

function (self_recv: S).m_t() {
    self_recv.t.m_t()
}

function (S).m_s() {
}

export type P = &S

export interface I {
    private function m_t()
}

function main() {
    let mutable s = S {}
    s.t.m_t()
    s.t.m_t()
    let mutable i: I = nil
    _ = i
    i = s.t
    i = s
    let ps = &s
    ps.m_s()
    ps.t.m_t()
    ps.t.m_t()
    i = ps.t
    i = ps
    let p: P = ps
    (*p).m_s()
    p.m_s()
    i = *p
    i = p
    p.t.m_t()
    p.m_t()
    i = p.t
    i = p
}

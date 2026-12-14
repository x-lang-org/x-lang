// errorcheck
// Copyright 2020 The Go Authors. All rights reserved.  Use of this
// source code is governed by a BSD-style license that can be found in
// the LICENSE file.

// X 0.0.1 — test/fixedbugs/issue43384.x
module p

export type T = integer

export function (T).mv() {
}

export function (&T).mp() {
}

export struct P1 {
    export t: T,
}

export function (self_recv: &P1).mp() {
    self_recv.t.mp()
}

export function (self_recv: P1).mv() {
    self_recv.t.mv()
}

export struct P2 {
    export t: &T,
}

export function (self_recv: P2).mp() {
    self_recv.t.mp()
}

export function (self_recv: P2).mv() {
    self_recv.t.mv()
}

export type P3 = &struct { export t: T }

export type P4 = &struct { export t: &T }

function _() {
    {
        let mutable p = P1 {}
        p.t.mv()
        (&p).t.mv()
        (*(&p)).t.mv()
        p.t.mp()
        (&p).t.mp()
        (*(&p)).t.mp()
    }
    {
        let mutable p = P2 {}
        p.t.mv()
        (&p).t.mv()
        (*(&p)).t.mv()
        p.t.mp()
        (&p).t.mp()
        (*(&p)).t.mp()
    }
    {
        let mutable p: P3 = nil
        p.mv()
        (&p).mv()
        (*(&p)).mv()
        (**(&p)).t.mv()
        (*p).t.mv()
        (&(*p)).t.mv()
        p.mp()
        (&p).mp()
        (*(&p)).mp()
        (**(&p)).t.mp()
        (*p).t.mp()
        (&(*p)).t.mp()
    }
    {
        let mutable p: P4 = nil
        p.mv()
        (&p).mv()
        (*(&p)).mv()
        (**(&p)).t.mv()
        (*p).t.mv()
        (&(*p)).t.mv()
        p.mp()
        (&p).mp()
        (*(&p)).mp()
        (**(&p)).t.mp()
        (*p).t.mp()
        (&(*p)).t.mp()
    }
}

function _() {
    struct P5 {
        export t: T,
    }
    struct P6 {
        export t: &T,
    }
    type P7 = &struct { export t: T }
    type P8 = &struct { export t: &T }
    {
        let mutable p = P5 {}
        p.t.mv()
        (&p).t.mv()
        (*(&p)).t.mv()
        p.t.mp()
        (&p).t.mp()
        (*(&p)).t.mp()
    }
    {
        let mutable p = P6 {}
        p.t.mv()
        (&p).t.mv()
        (*(&p)).t.mv()
        p.t.mp()
        (&p).t.mp()
        (*(&p)).t.mp()
    }
    {
        let mutable p: P7 = nil
        p.mv()
        (&p).mv()
        (*(&p)).mv()
        (**(&p)).t.mv()
        (*p).t.mv()
        (&(*p)).t.mv()
        p.mp()
        (&p).mp()
        (*(&p)).mp()
        (**(&p)).t.mp()
        (*p).t.mp()
        (&(*p)).t.mp()
    }
    {
        let mutable p: P8 = nil
        p.mv()
        (&p).mv()
        (*(&p)).mv()
        (**(&p)).t.mv()
        (*p).t.mv()
        (&(*p)).t.mv()
        p.mp()
        (&p).mp()
        (*(&p)).mp()
        (**(&p)).t.mp()
        (*p).t.mp()
        (&(*p)).t.mp()
    }
}

// errorcheck -0 -m -l
// Copyright 2015 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.
// Test escape analysis for interface conversions.

// X 0.0.1 — test/escape_iface.x
module escape

let mutable sink: any

export interface M {
    function m()
}

function mescapes(m: M) {
    sink = m
}

function mdoesnotescape(m: M) {
}

// Tests for type stored directly in iface and with value receiver method.
export struct M0 {
    p: &integer,
}

export function (M0).m() {
}

function eface_escape0() {
    {
        let mutable i = 0
        let v = M0 { p: &i }
        let x: M = v
        _ = x
    }
    {
        let mutable i = 0
        let v = M0 { p: &i }
        let x: M = v
        sink = x
    }
    {
        let mutable i = 0
        let v = M0 { p: &i }
        let x: M = v
        let v1 = assert_as<M0>(x)
        _ = v1
    }
    {
        let mutable i = 0
        let v = M0 { p: &i }
        let x: M = v
        let v1 = assert_as<M0>(x)
        sink = v1
    }
    {
        let mutable i = 0
        let v = M0 { p: &i }
        let x: M = v
        x.m()
    }
    {
        let mutable i = 0
        let v = M0 { p: &i }
        let x: M = v
        mescapes(x)
    }
    {
        let mutable i = 0
        let v = M0 { p: &i }
        let x: M = v
        mdoesnotescape(x)
    }
}

// Tests for type stored indirectly in iface and with value receiver method.
export struct M1 {
    p: &integer,
    x: integer,
}

export function (M1).m() {
}

function eface_escape1() {
    {
        let mutable i = 0
        let v = M1 { p: &i, x: 0 }
        let x: M = v
        _ = x
    }
    {
        let mutable i = 0
        let v = M1 { p: &i, x: 0 }
        let x: M = v
        sink = x
    }
    {
        let mutable i = 0
        let v = M1 { p: &i, x: 0 }
        let x: M = v
        let v1 = assert_as<M1>(x)
        _ = v1
    }
    {
        let mutable i = 0
        let v = M1 { p: &i, x: 0 }
        let x: M = v
        let v1 = assert_as<M1>(x)
        sink = v1
    }
    {
        let mutable i = 0
        let v = M1 { p: &i, x: 0 }
        let x: M = v
        x.m()
    }
    {
        let mutable i = 0
        let v = M1 { p: &i, x: 0 }
        let x: M = v
        mescapes(x)
    }
    {
        let mutable i = 0
        let v = M1 { p: &i, x: 0 }
        let x: M = v
        mdoesnotescape(x)
    }
}

// Tests for type stored directly in iface and with pointer receiver method.
export struct M2 {
    p: &integer,
}

export function (&M2).m() {
}

function eface_escape2() {
    {
        let mutable i = 0
        let v = &M2 { p: &i }
        let x: M = v
        _ = x
    }
    {
        let mutable i = 0
        let v = &M2 { p: &i }
        let x: M = v
        sink = x
    }
    {
        let mutable i = 0
        let v = &M2 { p: &i }
        let x: M = v
        let v1 = assert_as<&M2>(x)
        _ = v1
    }
    {
        let mutable i = 0
        let v = &M2 { p: &i }
        let x: M = v
        let v1 = assert_as<&M2>(x)
        sink = v1
    }
    {
        let mutable i = 0
        let v = &M2 { p: &i }
        let x: M = v
        let v1 = assert_as<&M2>(x)
        sink = *v1
    }
    {
        let mutable i = 0
        let v = &M2 { p: &i }
        let x: M = v
        let (v1, ok) = try_as<&M2>(x)
        sink = *v1
        _ = ok
    }
    {
        let mutable i = 0
        let v = &M2 { p: &i }
        let x: M = v
        x.m()
    }
    {
        let mutable i = 0
        let v = &M2 { p: &i }
        let x: M = v
        mescapes(x)
    }
    {
        let mutable i = 0
        let v = &M2 { p: &i }
        let x: M = v
        mdoesnotescape(x)
    }
}

export struct T1 {
    p: &integer,
}

export struct T2 {
    export t1: T1,
}

function dot_type_escape() -> &T2 {
    let mutable x: any = nil
    x = &T1 { p: &integer::zero() }
    return &T2 { t1: *assert_as<&T1>(x) }
}

function dot_type_escape2() {
    {
        let i = 0
        let j = 0
        let mutable v: integer = 0
        let mutable ok: boolean = false
        let x: any = i
        let y: any = j
        *(&v) = assert_as<integer>(x)
        (*(&v), *(&ok)) = try_as<integer>(y)
    }
    {
        let i = 0
        let j = 0
        let mutable ok: boolean = false
        let x: any = i
        let y: any = j
        sink = assert_as<integer>(x)
        (sink, *(&ok)) = try_as<integer>(y)
    }
    {
        let mutable i = 0
        let mutable j = 0
        let mutable ok: boolean = false
        let x: any = &i
        let y: any = &j
        sink = assert_as<&integer>(x)
        (sink, *(&ok)) = try_as<&integer>(y)
    }
}

function issue42279() {
    interface I {
        function m()
    }
    struct T {
        export i: I,
    }
    let i: I = T {}
    i.m()
}

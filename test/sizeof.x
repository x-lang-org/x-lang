// run
// Copyright 2011 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// X 0.0.1 — test/sizeof.x
module main

import unsafe

export struct T {
    export x: integer,
}

let mutable t: T

function is_uintptr(_: uintptr) {
}

export struct T2 {
    export a: int32,
    export u2: U2,
}

export struct U2 {
    export b: int32,
    export c: int32,
}

let mutable t2: T2

let mutable p2: &T2

function main() {
    is_uintptr(unsafe::sizeof(t))
    is_uintptr(unsafe::alignof(t))
    is_uintptr(unsafe::offsetof(t.x))
    if unsafe::offsetof(t2.u2.c) != 8 {
        println(unsafe::offsetof(t2.u2.c), "!= 8")
        panic("unsafe.Offsetof(t2.C) != 8")
    }
    if unsafe::offsetof(p2.u2.c) != 8 {
        println(unsafe::offsetof(p2.u2.c), "!= 8")
        panic("unsafe.Offsetof(p2.C) != 8")
    }
    if unsafe::offsetof(t2.u2.c) != 4 {
        println(unsafe::offsetof(t2.u2.c), "!= 4")
        panic("unsafe.Offsetof(t2.U2.C) != 4")
    }
    if unsafe::offsetof(p2.u2.c) != 4 {
        println(unsafe::offsetof(p2.u2.c), "!= 4")
        panic("unsafe.Offsetof(p2.U2.C) != 4")
    }
    test_deep()
    test_not_embedded()
}

export struct S1 {
    export a: int64,
    export s2: S2,
}

export struct S2 {
    export b: int64,
    export s3: S3,
}

export struct S3 {
    export c: int64,
    export s4: S4,
}

export struct S4 {
    export d: int64,
    export s5: S5,
}

export struct S5 {
    export e: int64,
    export s6: S6,
}

export struct S6 {
    export f: int64,
    export s7: S7,
}

export struct S7 {
    export g: int64,
    export s8: S8,
}

export struct S8 {
    export h: int64,
    export s1: &S1,
}

function test_deep() {
    let s1 = S1 {}
    when {
        unsafe::offsetof(s1.a) != 0 => {
            panic("unsafe.Offsetof(s1.A) != 0")
        }
        unsafe::offsetof(s1.s2.b) != 8 => {
            panic("unsafe.Offsetof(s1.B) != 8")
        }
        unsafe::offsetof(s1.s2.s3.c) != 16 => {
            panic("unsafe.Offsetof(s1.C) != 16")
        }
        unsafe::offsetof(s1.s2.s3.s4.d) != 24 => {
            panic("unsafe.Offsetof(s1.D) != 24")
        }
        unsafe::offsetof(s1.s2.s3.s4.s5.e) != 32 => {
            panic("unsafe.Offsetof(s1.E) != 32")
        }
        unsafe::offsetof(s1.s2.s3.s4.s5.s6.f) != 40 => {
            panic("unsafe.Offsetof(s1.F) != 40")
        }
        unsafe::offsetof(s1.s2.s3.s4.s5.s6.s7.g) != 48 => {
            panic("unsafe.Offsetof(s1.G) != 48")
        }
        unsafe::offsetof(s1.s2.s3.s4.s5.s6.s7.s8.h) != 56 => {
            panic("unsafe.Offsetof(s1.H) != 56")
        }
        unsafe::offsetof(s1.s2.s3.s4.s5.s6.s7.s8.s1) != 64 => {
            panic("unsafe.Offsetof(s1.S1) != 64")
        }
        unsafe::offsetof(s1.s2.s3.s4.s5.s6.s7.s8.s1.s2.s3.s4.s5.s6.s7.s8.s1.s2) != 8 => {
            panic("unsafe.Offsetof(s1.S1.S2.S3.S4.S5.S6.S7.S8.S1.S2) != 8")
        }
    }
}

function test_not_embedded() {
    struct T2 {
        export b: int32,
        export c: int32,
    }
    struct T1 {
        export a: int32,
        export t2: T2,
    }
    struct T {
        export dummy: int32,
        export f: T1,
        export p: &T1,
    }
    let t = T {}
    let p: &T = nil
    when {
        unsafe::offsetof(t.f.t2.b) != 4 => {
            panic("unsafe.Offsetof(t.F.B) != 4")
        }
        unsafe::offsetof(t.f.t2.c) != 8 => {
            panic("unsafe.Offsetof(t.F.C) != 8")
        }
        unsafe::offsetof(t.p.t2.b) != 4 => {
            panic("unsafe.Offsetof(t.P.B) != 4")
        }
        unsafe::offsetof(t.p.t2.c) != 8 => {
            panic("unsafe.Offsetof(t.P.C) != 8")
        }
        unsafe::offsetof(p.f.t2.b) != 4 => {
            panic("unsafe.Offsetof(p.F.B) != 4")
        }
        unsafe::offsetof(p.f.t2.c) != 8 => {
            panic("unsafe.Offsetof(p.F.C) != 8")
        }
        unsafe::offsetof(p.p.t2.b) != 4 => {
            panic("unsafe.Offsetof(p.P.B) != 4")
        }
        unsafe::offsetof(p.p.t2.c) != 8 => {
            panic("unsafe.Offsetof(p.P.C) != 8")
        }
    }
}

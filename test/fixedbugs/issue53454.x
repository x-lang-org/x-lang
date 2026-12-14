// compile
// Copyright 2022 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// X 0.0.1 — test/fixedbugs/issue53454.x
module main

import unsafe as _

export struct T1 {
    export a: T5,
    export b: T2,
    export c: T7,
    export d: T4,
}

export struct T2 {
    export t3: T3,
    export a: float,
    export e: float,
    export c: float,
}

export struct T3 {
    export f: float,
    export g: float,
    export h: float,
    export i: float,
    export j: float,
    export k: float,
    export l: float,
}

export struct T4 {
    export m: float,
    export n: float,
    export o: float,
    export p: float,
}

export struct T5 {
    export q: float,
    export r: float,
    export s: float,
    export t: float,
    export u: float,
    export v: float,
}

export struct T6 {
    export t9: T9,
    export c: T10,
}

export struct T7 {
    export t10: T10,
    export t11: T11,
}

export struct T8 {
    export t9: T9,
    export c: T7,
}

export struct T9 {
    export a: T5,
    export b: T3,
    export d: T4,
}

export struct T10 {
    export w: float,
}

export struct T11 {
    export x: float,
    export y: float,
}

export function main_test(x: T1, y: T8, z: T6) -> float {
    return test(x.b, x.a, x.d, x.c, y.t9.b, y.t9.a, y.t9.d, y.c, z.t9.b, z.t9.a, z.t9.d, T7 { t10: T10 { w: z.c.w }, t11: T11 {} })
}

//x:linkname test main.Test
export extern function test(a: T2, b: T5, c: T4, d: T7, e: T3, f: T5, g: T4, h: T7, i: T3, j: T5, k: T4, l: T7) -> float

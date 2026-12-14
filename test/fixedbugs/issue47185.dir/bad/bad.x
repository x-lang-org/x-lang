// Copyright 2021 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// X 0.0.1 — test/fixedbugs/issue47185.dir/bad/bad.x
module a

import "C" as c

export function bad() {
    let m = ({int64: A})::new()
    let a = m[0]
    if a.b.c1.d2.e2.f1.length() != 0 or a.b.c1.d2.e2.f2.length() != 0 or a.b.c1.d2.e2.f3.length() != 0 or a.b.c1.d2.e2.f4.length() != 0 or a.b.c1.d2.e2.f5.length() != 0 or a.b.c1.d2.e2.f6.length() != 0 or a.b.c1.d2.e2.f7.length() != 0 or a.b.c1.d2.e2.f8.length() != 0 or a.b.c1.d2.e2.f9.length() != 0 or a.b.c1.d2.e2.f10.length() != 0 or a.b.c1.d2.e2.f11.length() != 0 or a.b.c1.d2.e2.f16.length() != 0 {
        panic("bad")
    }
    c::malloc(100)
}

export struct A {
    export b: B,
}

export struct B {
    export c1: C,
    export c2: C,
}

export struct C {
    export d1: D,
    export d2: D,
}

export struct D {
    export e1: E,
    export e2: E,
    export e3: E,
    export e4: E,
}

export struct E {
    export f1: string,
    export f2: string,
    export f3: string,
    export f4: string,
    export f5: string,
    export f6: string,
    export f7: string,
    export f8: string,
    export f9: string,
    export f10: string,
    export f11: string,
    export f12: string,
    export f13: string,
    export f14: string,
    export f15: string,
    export f16: string,
}

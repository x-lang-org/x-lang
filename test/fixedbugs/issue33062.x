// run
// Copyright 2019 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.
// Issue 33062: gccgo generates incorrect type equality
// functions.

// X 0.0.1 — test/fixedbugs/issue33062.x
module main

struct SimpleStruct {
    int: integer,
    string: string,
}

struct ComplexStruct {
    int: integer,
    simple_struct: SimpleStruct,
}

function main() {
    let x = ComplexStruct { int: 1, simple_struct: SimpleStruct { int: 2, string: "xxx" } }
    let ix = x as any
    let y = ComplexStruct { int: 1, simple_struct: SimpleStruct { int: 2, string: "yyy" } }
    let iy = y as any
    if ix != ix {
        panic("FAIL")
    }
    if ix == iy {
        panic("FAIL")
    }
}

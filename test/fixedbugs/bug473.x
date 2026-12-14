// run
// Copyright 2013 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.
// Used to be miscompiled by gccgo, due to a bug in handling
// initialization ordering.

// X 0.0.1 — test/fixedbugs/bug473.x
module main

export function f(a: [any]...) -> any {
    let mutable s = 0
    for v in a {
        s += assert_as<integer>(v)
    }
    return s
}

export let v1 = f(v10, v4, v3, v11)

export let v2 = f(v1)

export let v3 = f(1)

export let v4 = f(2)

export let v5 = f(3)

export let v6 = f(4)

export let v7 = f(5)

export let v8 = f(v14, v7, v3, v6, v5)

export let v9 = f(v4, f(v12))

export let v10 = f(v4, v9)

export let v11 = f(6)

export let v12 = f(v5, v3, v8)

export let v13 = f(7)

export let v14 = f(8)

function expect(name: string, a: any, b: integer) {
    if assert_as<integer>(a) != b {
        panic(name)
    }
}

function main() {
    expect("V1", v1, 38)
    expect("V2", v2, 38)
    expect("V3", v3, 1)
    expect("V4", v4, 2)
    expect("V5", v5, 3)
    expect("V6", v6, 4)
    expect("V7", v7, 5)
    expect("V8", v8, 21)
    expect("V9", v9, 27)
    expect("V10", v10, 29)
    expect("V11", v11, 6)
    expect("V12", v12, 25)
    expect("V13", v13, 7)
    expect("V14", v14, 8)
}

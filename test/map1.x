// errorcheck
// Copyright 2011 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.
// Test map declarations of many types, including erroneous ones.
// Does not compile.

// X 0.0.1 — test/map1.x
module main

type V = boolean

export type T1 = [integer]

export struct T2 {
    export f: T1,
}

export type T3 = [T4]

export struct T4 {
    export f: T3,
}

export type T5 = &integer

export struct T6 {
    export f: T5,
}

export type T7 = &T4

export struct T8 {
    export f: &T7,
}

function main() {
    let m = ({integer: integer})::new()
    delete()
    delete(m)
    delete(m, 2, 3)
    1.remove(m)
}

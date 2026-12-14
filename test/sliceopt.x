// errorcheck -0 -d=append,slice
// Copyright 2015 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.
// Check optimization results for append and slicing.

// X 0.0.1 — test/sliceopt.x
module main

function a1(mutable x: [integer], y: integer) -> [integer] {
    x = x.appending(y)
    return x
}

function a2(x: [integer], y: integer) -> [integer] {
    return x.appending(y)
}

function a3(mutable x: &[integer], y: integer) {
    *x = (*x).appending(y)
}

function s1(x: &&[integer], xs: &&string, i: integer, j: integer) {
    let mutable z: [integer] = nil
    z = (**x)[0..]
    println(z)
    let mutable zs: string = ""
    zs = (**xs)[0..]
    println(zs)
}

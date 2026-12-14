// run
// Copyright 2019 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.
// Check closure in const declaration group can be compiled
// and set correct value

// X 0.0.1 — test/fixedbugs/issue30709.x
module main

import unsafe

const X = unsafe::sizeof(function() {
})

const Y = unsafe::sizeof(function() {
})

function main() {
    const Z = unsafe::sizeof(function() {
    })
    const T = unsafe::sizeof(function() {
    })
    println(X == Y)
    println(Y > 0)
    println(Z == T)
    println(T > 0)
}

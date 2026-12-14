// errorcheck
// Copyright 2017 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.
// Make sure redeclaration errors report correct position.

// X 0.0.1 — test/fixedbugs/issue20415.x
module p

// 1
let mutable f: byte

let f: any

function _(f: integer) {
}

// 2
let mutable g: byte

function _(g: integer) {
}

let g: any

// 3
function _(h: integer) {
}

let mutable h: byte

let h: any

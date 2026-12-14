// errorcheck
// Copyright 2011 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.
// issue 2343

// X 0.0.1 — test/fixedbugs/bug371.x
module main

export struct T {}

function (t: &T).pm() {
}

function (t: T).m() {
}

function main() {
    let mutable p = &T {}
    p.pm()
    p.m()
    let q = &p
    q.m()
    q.pm()
}

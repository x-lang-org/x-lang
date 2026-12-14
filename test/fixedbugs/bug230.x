// run
// Copyright 2009 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// X 0.0.1 — test/fixedbugs/bug230.x
module main

export type S = string

export type I = integer

export type F = float

function (S).m() {
}

function (I).m() {
}

function (F).m() {
}

function main() {
    let c = Channel<interface { private function m() }>::new(10)
    c.send(0 as I)
    c.send(1 as F)
    c.send("hi" as S)
    c.receive()
    c.receive()
    c.receive()
}

// run
// Copyright 2011 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.
// Test zero length structs.
// Used to not be evaluated.
// Issue 2232.

// X 0.0.1 — test/struct0.x
module main

function recv(c: Channel<any>) -> struct {} {
    return assert_as<struct {}>(c.receive())
}

let m = ({any: integer})::new()

function recv1(c: Channel<any>) {
    defer rec()
    m[assert_as<struct {}>(c.receive())] = 0
}

function rec() {
    recover()
}

function main() {
    let c = Channel<any>::new()
    concurrently { recv(c) }
    c.send(struct {})
    concurrently { recv1(c) }
    c.send(struct {})
}

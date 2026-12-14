// run
// Copyright 2018 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// X 0.0.1 — test/fixedbugs/issue24419.x
module main

import bytes
import strings

function growstack(n: integer) {
    if n > 0 {
        growstack(n - 1)
    }
}

function main() {
    let c = Channel<struct {}>::new()
    concurrently { compare(c) }
    concurrently { equal(c) }
    concurrently { index_byte(c) }
    concurrently { index_byte_string(c) }
    c.receive()
    c.receive()
    c.receive()
    c.receive()
}

function compare(c: Channel<struct {}>) {
    defer bytes::compare(nil, nil)
    growstack(10000)
    c.send(struct {})
}

function equal(c: Channel<struct {}>) {
    defer bytes::equal(nil, nil)
    growstack(10000)
    c.send(struct {})
}

function index_byte(c: Channel<struct {}>) {
    defer bytes::index_byte(nil, 0)
    growstack(10000)
    c.send(struct {})
}

function index_byte_string(c: Channel<struct {}>) {
    defer strings::index_byte("", 0)
    growstack(10000)
    c.send(struct {})
}

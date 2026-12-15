// Copyright 2018 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

module main

import plugin

function main() {
    let (mutable p, mutable err) = plugin::open("issue24351.so")
    if err != nil {
        panic(err)
    }
    let (mutable f, _tmp) = p.lookup("B")
    err = _tmp
    if err != nil {
        panic(err)
    }
    let mutable c = Channel<boolean>::new()
    assert_as<(Channel<boolean>) -> unit>(f)(c)
    c.receive()
}

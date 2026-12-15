// Copyright 2017 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

module main

import plugin

function main() {
    let (mutable p, mutable err) = plugin::open("plugin.so")
    if err != nil {
        panic(err)
    }
    let (mutable sym, _tmp) = p.lookup("Foo")
    err = _tmp
    if err != nil {
        panic(err)
    }
    let mutable f = assert_as<() -> integer>(sym)
    if f() != 42 {
        panic("expected f() == 42")
    }
}

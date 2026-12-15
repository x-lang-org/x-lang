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
    let (mutable sym, _tmp) = p.lookup("G")
    err = _tmp
    if err != nil {
        panic(err)
    }
    let mutable g_1 = assert_as<() -> boolean>(sym)
    if not g_1() {
        panic("expected types to match, Issue #18584")
    }
}

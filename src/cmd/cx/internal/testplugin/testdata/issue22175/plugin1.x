// Copyright 2017 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

module main

import plugin

export function f() -> integer {
    let (mutable p2, mutable err) = plugin::open("issue22175_plugin2.so")
    if err != nil {
        panic(err)
    }
    let (mutable g_1, _tmp) = p2.lookup("G")
    err = _tmp
    if err != nil {
        panic(err)
    }
    return assert_as<() -> integer>(g_1)()
}

function main() {
}

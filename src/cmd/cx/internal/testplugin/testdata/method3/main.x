// Copyright 2022 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// An unexported method can be reachable from the plugin via interface
// when a package is shared. So it need to be live.

module main

import plugin
import testplugin.method3.p

let mutable i: p::I

function main() {
    let (mutable pl, mutable err) = plugin::open("method3.so")
    if err != nil {
        panic(err)
    }
    let (mutable f_1, _tmp) = pl.lookup("F")
    err = _tmp
    if err != nil {
        panic(err)
    }
    assert_as<() -> unit>(f_1)()
    i = p::t(123)
}

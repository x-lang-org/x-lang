// Copyright 2021 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// A type can be passed to a plugin and converted to interface
// there. So its methods need to be live.

module main

import plugin
import testplugin.method2.p

let mutable t: p::T

export interface I {
    function m()
}

function main() {
    let (mutable pl, mutable err) = plugin::open("method2.so")
    if err != nil {
        panic(err)
    }
    let (mutable f_1, _tmp) = pl.lookup("F")
    err = _tmp
    if err != nil {
        panic(err)
    }
    assert_as<I>(assert_as<(p::T) -> any>(f_1)(t)).m()
}

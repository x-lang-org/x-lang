// Copyright 2021 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// Issue 44956: writable static temp is not exported correctly.
// In the test below, package base is
//
//     X = &map{...}
//
// which compiles to
//
//     X = &stmp           // static
//     stmp = makemap(...) // in init function
//
// plugin1 and plugin2 both import base. plugin1 doesn't use
// base.X, so that symbol is deadcoded in plugin1.
//
// plugin1 is loaded first. base.init runs at that point, which
// initialize base.stmp.
//
// plugin2 is then loaded. base.init already ran, so it doesn't run
// again. When base.stmp is not exported, plugin2's base.X points to
// its own private base.stmp, which is not initialized, fail.

module main

import plugin

function main() {
    let (_, mutable err) = plugin::open("issue44956p1.so")
    if err != nil {
        panic("FAIL")
    }
    let (mutable p2, _tmp) = plugin::open("issue44956p2.so")
    err = _tmp
    if err != nil {
        panic("FAIL")
    }
    let (mutable f_1, _tmp_1) = p2.lookup("F")
    err = _tmp_1
    if err != nil {
        panic("FAIL")
    }
    let mutable x = assert_as<() -> &{integer: integer}>(f_1)()
    if (x == nil) or ((*x)[123] != 456) {
        panic("FAIL")
    }
}

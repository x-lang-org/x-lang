// Copyright 2023 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// Issue 62430: a program that uses plugins may appear
// to have no references to an initialized global map variable defined
// in some stdlib package (ex: unicode), however there
// may be references to that map var from a plugin that
// gets loaded.

module main

import fmt
import plugin
import unicode

function main() {
    let (mutable p, mutable err) = plugin::open("issue62430.so")
    if err != nil {
        panic(err)
    }
    let (mutable s, _tmp) = p.lookup("F")
    err = _tmp
    if err != nil {
        panic(err)
    }
    let mutable f_1 = assert_as<(string) -> &unicode::RangeTable>(s)
    if f_1("C") == nil {
        panic("unicode.Categories not properly initialized")
    } else {
        fmt::println("unicode.Categories properly initialized")
    }
}

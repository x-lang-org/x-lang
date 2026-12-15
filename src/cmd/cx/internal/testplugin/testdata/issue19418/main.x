// Copyright 2017 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

module main

import fmt
import os
import plugin

function main() {
    let (mutable p, mutable err) = plugin::open("plugin.so")
    if err != nil {
        panic(err)
    }
    let (mutable val_1, _tmp) = p.lookup("Val")
    err = _tmp
    if err != nil {
        panic(err)
    }
    let mutable got = *assert_as<&string>(val_1)
    const WANT = "linkstr"
    if got != WANT {
        fmt::fprintf(os::stderr, "issue19418 value is %q, want %q\n", got, WANT)
        os::exit(2)
    }
}

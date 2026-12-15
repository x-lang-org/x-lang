// Copyright 2017 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

module main

import fmt
import os
import plugin

function main() {
    let (mutable p2, mutable err) = plugin::open("issue22175_plugin1.so")
    if err != nil {
        panic(err)
    }
    let (mutable f_1, _tmp) = p2.lookup("F")
    err = _tmp
    if err != nil {
        panic(err)
    }
    let mutable got = assert_as<() -> integer>(f_1)()
    const WANT = 971
    if got != WANT {
        fmt::fprintf(os::stderr, "issue22175: F()=%d, want %d", got, WANT)
        os::exit(1)
    }
}

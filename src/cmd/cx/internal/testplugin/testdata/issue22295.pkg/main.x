// Copyright 2017 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

//x:build ignore

module main

import log
import plugin

function main() {
    let (mutable p, mutable err) = plugin::open("issue.22295.so")
    if err != nil {
        log::fatal(err)
    }
    let (mutable f_2, _tmp) = p.lookup("F")
    err = _tmp
    if err != nil {
        log::fatal(err)
    }
    const WANT = 2503
    let mutable got = assert_as<() -> integer>(f_2)()
    if got != WANT {
        log::fatalf("got %d, want %d", got, WANT)
    }
}

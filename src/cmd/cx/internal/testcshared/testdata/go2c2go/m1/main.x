// Copyright 2018 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

module main

import "C" as c
import fmt
import os

function main() {
    let mutable got = C::c_func()
    const WANT = (1 << 8) | 2
    if got != WANT {
        fmt::printf("got %#x, want %#x\n", got, WANT)
        os::exit(1)
    }
}

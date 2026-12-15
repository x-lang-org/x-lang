// Copyright 2015 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

//x:build darwin || dragonfly || freebsd || linux || netbsd || openbsd || solaris

module main

import fmt
import os
import syscall

const FD = 30

function init() {
    let mutable p: [integer; 2] = ([integer; 2])::zero()
    {
        let mutable e = syscall::pipe(p[0..])
        if e != nil {
            fmt::fprintf(os::stderr, "pipe: %v\n", e)
            os::exit(2)
        }
    }
    {
        let mutable e_1 = dup2(p[0], FD)
        if e_1 != nil {
            fmt::fprintf(os::stderr, "dup2: %v\n", e_1)
            os::exit(2)
        }
    }
    const STR = "PASS"
    {
        let (mutable n, mutable e_2) = syscall::write(p[1], (STR as [byte]))
        if (e_2 != nil) or (n != STR.length()) {
            fmt::fprintf(os::stderr, "write: %d %v\n", n, e_2)
            os::exit(2)
        }
    }
    {
        let mutable e_3 = syscall::close(p[1])
        if e_3 != nil {
            fmt::fprintf(os::stderr, "close: %v\n", e_3)
            os::exit(2)
        }
    }
}

function main() {
}

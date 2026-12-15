// Copyright 2017 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// This file is here just to cause problems.
// main.swig turns into a file also named main.go.
// Make sure cmd/go keeps them separate
// when both are passed to cx.

module main

import "C" as c
import fmt
import os

export function f() -> integer {
    return (C::f() as integer)
}

function main() {
    {
        let mutable x = (C::f() as integer)
        if x != 1 {
            fatal("x = %d, want 1", x)
        }
    }
    let mutable f_1 = fopen("main.go", "r")
    if f_1.swigcptr() == 0 {
        fatal("fopen failed")
    }
    if (((fgetc(f_1) != '/') or (fgetc(f_1) != '/')) or (fgetc(f_1) != ' ')) or (fgetc(f_1) != 'C') {
        fatal("read unexpected characters")
    }
    if fclose(f_1) != 0 {
        fatal("fclose failed")
    }
    println("OK")
}

function fatal(mutable f_1: string, mutable args: [any]...) {
    fmt::fprintln(os::stderr, fmt::sprintf(f_1, args...))
    os::exit(1)
}

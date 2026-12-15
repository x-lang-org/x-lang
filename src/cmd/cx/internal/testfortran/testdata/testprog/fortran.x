// Copyright 2016 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

module main

import "C" as c
import fmt
import os

export function the_answer() -> integer {
    return (C::the_answer() as integer)
}

function main() {
    {
        let mutable a = the_answer()
        if a != 42 {
            fmt::fprintln(os::stderr, "Unexpected result for The Answer. Got:", a, " Want: 42")
            os::exit(1)
        }
    }
    fmt::fprintln(os::stdout, "ok")
}

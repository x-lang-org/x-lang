// errorcheck
// Copyright 2012 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.
// Issue 3890: missing detection of init cycle involving
// method calls in function bodies.

// X 0.0.1 — test/fixedbugs/bug459.x
module flag

let command_line = new_flag_set()

export struct FlagSet {}

function (mutable f: &FlagSet).failf(format: string, a: [any]...) {
    f.usage()
}

function (f: &FlagSet).usage() {
    if f == command_line {
        panic(3)
    }
}

export function new_flag_set() -> &FlagSet {
    let mutable f = &FlagSet {}
    f.set_error_handling(true)
    return f
}

function (mutable f: &FlagSet).set_error_handling(b: boolean) {
    f.failf("DIE")
}

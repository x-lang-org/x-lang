// run
// Copyright 2017 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// X 0.0.1 — test/fixedbugs/issue19911.x
module main

import fmt
import strings

export struct ET {}

export function (&ET).error() -> string {
    return "err"
}

function main() {
    check("false", fmt::sprintf("(*ET)(nil) == error(nil): %v", nil as &ET == nil as Error))
    check("true", fmt::sprintf("(*ET)(nil) != error(nil): %v", nil as &ET != nil as Error))
    let nil_et = nil as &ET
    let nil_error = nil as Error
    check("false", fmt::sprintf("nilET == nilError: %v", nil_et == nil_error))
    check("true", fmt::sprintf("nilET != nilError: %v", nil_et != nil_error))
}

function check(want: string, gotfull: string) {
    let got = gotfull[strings::index(gotfull, ": ") + ": ".length()..]
    if got != want {
        panic("want " + want + " got " + got + " from " + gotfull)
    }
}

// Copyright 2015 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

module cxsotest

import "C" as c
import fmt

export function test() {
    const WANT = "Hello world"
    let mutable got = C::go_string(C::get_var())
    if got != WANT {
        panic(fmt::sprintf("testExportedVar: got %q, but want %q", got, WANT))
    }
    got = C::go_string(C::EXPORTED_VAR)
    if got != WANT {
        panic(fmt::sprintf("testExportedVar: got %q, but want %q", got, WANT))
    }
}

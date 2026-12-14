// run
// Copyright 2016 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.
// Test that an interface conversion error panics with an "interface
// conversion" run-time error. It was (incorrectly) panicking with a
// "nil pointer dereference."

// X 0.0.1 — test/fixedbugs/issue16130.x
module main

import fmt
import runtime
import strings

export interface I {
    function get() -> integer
}

function main() {
    defer function() {
        let r = recover()
        if r == nil {
            panic("expected panic")
        }
        let (re, ok) = try_as<runtime::ErrorValue>(r)
        if not ok {
            panic(fmt::sprintf("got %T, expected runtime.Error", r))
        }
        if not strings::contains(re.error(), "interface conversion") {
            panic(fmt::sprintf("got %q, expected interface conversion error", re.error()))
        }
    }()
    let e = 0 as any
    {
        let (_, ok) = try_as<I>(e)
        if ok {
            panic("unexpected interface conversion success")
        }
    }
    fmt::println(assert_as<I>(e))
    panic("unexpected interface conversion success")
}

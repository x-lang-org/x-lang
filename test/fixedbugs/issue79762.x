// run
// Copyright 2026 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.
// Make sure we get the right line number for nil pointer panics.

// X 0.0.1 — test/fixedbugs/issue79762.x
module main

import fmt
import runtime.debug
import strings

export struct T {
    a: integer,
}

function (mutable t: &T).foo() {
    t.a = 3
}

function f1() {
    let mutable t: &T = nil
    (*t).foo()
}

export struct U {
    export v: V,
}

function (self_recv: &U).set_x() {
    self_recv.v.set_x()
}

export struct V {
    x: integer,
}

function (mutable v: &V).set_x() {
    v.x = 7
}

function f2() {
    let mutable u: &U = nil
    u.v.set_x()
}

function check(stack: string, good: [string], bad: [string]) {
    for g in good {
        if not strings::contains(stack, g) {
            fmt::println(stack)
            fmt::printf("ERROR: stack doesn't contain %s\n", g)
        }
    }
    for b in bad {
        if strings::contains(stack, b) {
            fmt::println(stack)
            fmt::printf("ERROR: stack contains %s\n", b)
        }
    }
}

function test1() {
    defer function() {
        let r = recover()
        if r == nil {
            fmt::println("ERROR: f1 should have panicked")
            return
        }
        check(debug::stack() as string, ["f1", "issue79762.go:27"], ["foo"])
    }()
    f1()
}

function test2() {
    defer function() {
        let r = recover()
        if r == nil {
            fmt::println("ERROR: f2 should have panicked")
            return
        }
        check(debug::stack() as string, ["f2", "issue79762.go:43"], ["setX"])
    }()
    f2()
}

function main() {
    test1()
    test2()
}

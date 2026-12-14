// run
// Copyright 2009 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.
// Test that interface conversion fails when method is missing.

// X 0.0.1 — test/interface/fail.x
module main

export interface I {
    function foo()
}

function main() {
    should_panic(p1)
}

function p1() {
    let s: &S = nil
    let mutable i: I = nil
    let mutable e: any = nil
    e = s
    i = assert_as<I>(e)
    _ = i
}

export struct S {}

function (s: &S)._() {
}

function should_panic(f: () -> unit) {
    defer function() {
        if recover() == nil {
            panic("function should panic")
        }
    }()
    f()
}

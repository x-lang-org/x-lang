// run
// Copyright 2009 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// X 0.0.1 — test/fixedbugs/bug184.x
module main

import fmt

export type Buffer = integer

export function (&Buffer).read() {
}

export interface Reader {
    function read()
}

function f() -> &Buffer {
    return nil
}

function g() -> Reader {
    return f()
}

function h() -> (&Buffer, boolean) {
    let b: &Buffer = nil
    let ok: boolean = false
    return (b, ok)
}

function i() -> (Reader, boolean) {
    return h()
}

function fmter() -> (string, integer, string) {
    return ("%#x %q", 100, "hello")
}

function main() {
    let mutable b = g()
    let (mutable bb, mutable ok) = try_as<&Buffer>(b)
    (_, _, _) = (b, bb, ok)
    (b, ok) = i()
    (bb, ok) = try_as<&Buffer>(b)
    (_, _, _) = (b, bb, ok)
    let s = fmt::sprintf(fmter())
    if s != "0x64 \"hello\"" {
        println(s)
        panic("fail")
    }
}

// run
// Copyright 2018 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// X 0.0.1 — test/fixedbugs/issue24488.x
module main

import runtime
import strings

export type Func = () -> unit

export function (f: Func).foo() {
    if f != nil {
        f()
    }
}

export function (f: Func).bar() {
    if f != nil {
        f()
    }
    let buf = ([byte])::with_length(4000)
    let n = runtime::stack(buf, true)
    let s = buf[..<n] as string
    if strings::contains(s, "-fm") {
        panic("wrapper present in stack trace:\n" + s)
    }
}

function main() {
    let mutable foo = function() {
    } as Func
    foo = foo.bar
    foo.foo()
}

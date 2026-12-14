// Copyright 2024 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// X 0.0.1 — test/fixedbugs/issue68526.dir/main.x
module main

import fmt
import "issue68526.dir/a"

function main() {
    unexported()
    exported()
}

function unexported() {
    let want = struct { export f: integer } {}
    if want as any != a::B {} as any or want as any != a::f() as any {
        panic("zero value of alias and concrete type not identical")
    }
}

function exported() {
    let astr: a::A<string> = any::zero()
    let aint: a::A<integer> = any::zero()
    if astr as any != struct { export f: string } {} as any or aint as any != struct { export f: integer } {} as any {
        panic("zero value of alias and concrete type not identical")
    }
    if astr as any == aint as any {
        panic("zero value of struct{ F string } and struct{ F int } are not distinct")
    }
    {
        let got = fmt::sprintf("%T", astr)
        if got != "struct { F string }" {
            panic(got)
        }
    }
}

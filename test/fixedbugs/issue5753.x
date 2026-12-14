// run
// Copyright 2013 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.
// issue 5753: bad typecheck info causes escape analysis to
// not run on method thunks.

// X 0.0.1 — test/fixedbugs/issue5753.x
module main

export struct Thing {}

function (t: &Thing).broken(s: string) -> [string] {
    let foo = ([string; 1]) { s }
    return foo[..]
}

function main() {
    let t = &Thing {}
    let f = t.broken
    let s = f("foo")
    _ = f("bar")
    if s[0] != "foo" {
        panic("s[0] != \"foo\"")
    }
}

// errorcheck -0 -l -m
// Copyright 2017 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.
// Issue 21709: range expression overly escapes.

// X 0.0.1 — test/fixedbugs/issue21709.x
module p

export struct S {}

export function (s: &S).inc() {
}

export let mutable n: integer

export function f1() {
    let s = S {}
    {
        let mutable i = 0
        while i < n {
            let fs: [() -> unit] = [s.inc]
            for f in fs {
                f()
            }
            i += 1
        }
    }
}

export function f2() {
    let s = S {}
    {
        let mutable i = 0
        while i < n {
            for f in [s.inc] {
                f()
            }
            i += 1
        }
    }
}

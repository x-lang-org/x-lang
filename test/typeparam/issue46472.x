// run
// Copyright 2021 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// X 0.0.1 — test/typeparam/issue46472.x
module main

function foo<T>(d: T) {
    when d as any is {
        string as v => {
            if v != "x" {
                panic("unexpected v: " + v)
            }
        }
    }
}

function main() {
    foo("x")
}

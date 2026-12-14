// run
// Copyright 2016 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// X 0.0.1 — test/fixedbugs/issue17039.x
module main

export type S = [S]

function main() {
    let mutable s: S = nil
    s = s.appending(s)
    if s[0] != nil {
        println("BUG: s[0] != nil")
    }
}

// run
// Copyright 2024 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// X 0.0.1 — test/fixedbugs/issue68809.x
module main

function main() {
    let mutable cnt = 0
    {
        let mutable i = 1
        while i <= 11 {
            if i - 6 > 4 {
                cnt += 1
            }
            i += 1
        }
    }
    if cnt != 1 {
        panic("bad")
    }
}

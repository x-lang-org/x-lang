// Copyright 2021 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// X 0.0.1 — test/typeparam/mdempsky/10.dir/b.x
module main

import "./a"

let m = a::i<integer>.m

let mutable never_val: boolean

function main() {
    if never_val {
        m(nil)
    }
}

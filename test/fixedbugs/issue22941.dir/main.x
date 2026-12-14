// Copyright 2017 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// X 0.0.1 — test/fixedbugs/issue22941.dir/main.x
module main

import "./b" as p

export let mutable g: integer

function main() {
    if g == 101 {
        p::g(nil, nil)
    }
}

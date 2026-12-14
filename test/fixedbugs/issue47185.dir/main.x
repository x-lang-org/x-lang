// Copyright 2021 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// X 0.0.1 — test/fixedbugs/issue47185.dir/main.x
module main

import "issue47185.dir/bad" as bad

function main() {
    another()
    bad::bad()
}

function another() -> L {
    let m = ({string: L})::new()
    return m[""]
}

export struct L {
    export a: Data,
    export b: Data,
}

export struct Data {
    export f1: [[string]; 22],
}

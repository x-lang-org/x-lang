// errorcheck
// Copyright 2017 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// X 0.0.1 — test/fixedbugs/issue22794.x
module main

struct It {
    export floats: boolean,
    inner: string,
}

function main() {
    let i1 = It { floats: true }
    if i1.floats {
    }
    let i2 = &It { floats: false }
    _ = &It { inne_r: "foo" }
    _ = i2
}

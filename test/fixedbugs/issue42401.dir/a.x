// Copyright 2020 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// X 0.0.1 — test/fixedbugs/issue42401.dir/a.x
module a

let mutable s: string

function init() {
    s = "a"
}

export function get() -> string {
    return s
}

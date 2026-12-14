// Copyright 2021 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// X 0.0.1 — test/typeparam/issue50121.dir/main.x
module main

import "./a"

//x:noinline
export function build_int() -> integer {
    return a::build_int()
}

function main() {
    build_int()
}

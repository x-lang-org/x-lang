// Copyright 2022 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// X 0.0.1 — test/typeparam/issue51219.dir/main.x
module main

import "./a"
import fmt

function main() {
    let x: a::I<a::JsonRaw> = any::zero()
    fmt::printf("%v\n", x)
}

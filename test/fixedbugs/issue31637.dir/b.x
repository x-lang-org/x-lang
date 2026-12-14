// Copyright 2019 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// X 0.0.1 — test/fixedbugs/issue31637.dir/b.x
module main

import "./a"

export struct No {
    export edo: a::EDO,
}

export function x() -> No {
    return No {}
}

function main() {
    x()
}

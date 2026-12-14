// errorcheck -0 -m -l
// Copyright 2017 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// X 0.0.1 — test/fixedbugs/issue18419.dir/test.x
module main

import "./other"

export function in_my_code(e: &other::Exported) {
    e.member()
}

function main() {
}

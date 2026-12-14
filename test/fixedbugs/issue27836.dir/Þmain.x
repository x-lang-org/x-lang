// Copyright 2022 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// X 0.0.1 — test/fixedbugs/issue27836.dir/Þmain.x
module main

import fmt
import "./Þfoo" as þfoo
import "./Þfoo" as þblix

function main() {
    fmt::printf("Þfoo.Þbar(33) returns %v\n", þfoo::þbar(33))
    fmt::printf("Þblix.Þbar(33) returns %v\n", þfoo::þbar(33))
}

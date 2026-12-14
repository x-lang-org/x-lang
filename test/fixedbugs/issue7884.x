// compile
// Copyright 2014 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// X 0.0.1 — test/fixedbugs/issue7884.x
module main

import fmt

function main() {
    let ii: any = 5
    let (zz, err) = try_as<any>(ii)
    fmt::println(zz, err)
}

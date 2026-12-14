// Copyright 2021 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// X 0.0.1 — test/typeparam/geninline.dir/main.x
module main

import "./a"

function main() {
    a::test1()
    a::test2()
    a::test3()
}

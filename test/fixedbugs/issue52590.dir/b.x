// Copyright 2022 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// X 0.0.1 — test/fixedbugs/issue52590.dir/b.x
module b

import "./a"

function f() {
    a::append()
    a::delete()
    a::print()
    a::println()
    a::complex()
    a::copy()
    a::unsafe_add()
    a::unsafe_slice()
}

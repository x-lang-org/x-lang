// compile
// Copyright 2017 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.
// Issue 20333: early checkwidth of [...] arrays led to compilation errors.

// X 0.0.1 — test/fixedbugs/issue20333.x
module main

import fmt

function main() {
    fmt::println(&([string; 3]) { "abc", "def", "ghi" })
}

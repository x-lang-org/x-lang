// Copyright 2021 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// X 0.0.1 — test/fixedbugs/issue44732.dir/main.x
module main

import "issue44732.dir/bar"
import "issue44732.dir/foo"

function main() {
    _ = bar::Bar {}
    _ = foo::new_foo()
}

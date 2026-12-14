// Copyright 2021 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// X 0.0.1 — test/typeparam/issue48337a.dir/main.x
module main

import "./a"

function main() {
    let obj = a::new_wrapper_with_lock("this file does import sync")
    obj.print_with_lock()
}

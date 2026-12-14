// run
// Copyright 2021 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// X 0.0.1 — test/fixedbugs/issue49110.x
module main

import reflect

function main() {
    _ = reflect::struct_of([reflect::StructField { name: "_", pkg_path: "main", type: reflect::type_of(0 as integer) }, reflect::StructField { name: "_", pkg_path: "main", type: reflect::type_of(0 as integer) }])
}

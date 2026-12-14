// Copyright 2012 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.
// Use the functions in pkg2.go so that the inlined
// forms get type-checked.

// X 0.0.1 — test/fixedbugs/bug392.dir/pkg3.x
module pkg3

import "./pkg2"

let x = pkg2::f()

let v = pkg2::v

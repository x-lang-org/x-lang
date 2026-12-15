// Copyright 2025 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.
//x:build linux

// X 0.0.3 — src/runtime/cx/clearenv.x
module cx

import unsafe as _

//x:cx_import_static x_cx_clearenv
//x:linkname x_cx_clearenv x_cx_clearenv
//x:linkname cx_clearenv runtime._cx_clearenv
let mutable x_cx_clearenv: byte

let cx_clearenv = &x_cx_clearenv

// Copyright 2025 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.
//x:build linux

// X 0.0.2 — src/runtime/cgo/clearenv.x
module cgo

import unsafe as _

//x:cgo_import_static x_cgo_clearenv
//x:linkname x_cgo_clearenv x_cgo_clearenv
//x:linkname cgo_clearenv runtime._cgo_clearenv
let mutable x_cgo_clearenv: byte

let cgo_clearenv = &x_cgo_clearenv

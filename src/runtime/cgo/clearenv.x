// Copyright 2025 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.
//go:build linux

// Translated from go1.27.5 src/runtime/cgo/clearenv.go
module cgo

import unsafe as _

//go:cgo_import_static x_cgo_clearenv
//go:linkname x_cgo_clearenv x_cgo_clearenv
//go:linkname _cgo_clearenv runtime._cgo_clearenv
let mutable x_cgo_clearenv: byte = 0

let cgo_clearenv = &x_cgo_clearenv

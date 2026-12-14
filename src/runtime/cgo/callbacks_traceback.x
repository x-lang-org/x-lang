// Copyright 2016 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.
//go:build darwin || linux

// Translated from go1.27.5 src/runtime/cgo/callbacks_traceback.go
module cgo

import unsafe as _

//go:cgo_import_static x_cgo_callers
//go:linkname x_cgo_callers x_cgo_callers
//go:linkname _cgo_callers _cgo_callers
let mutable x_cgo_callers: byte = 0

let cgo_callers = &x_cgo_callers

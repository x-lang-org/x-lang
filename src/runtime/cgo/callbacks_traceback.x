// Copyright 2016 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.
//x:build darwin || linux

// X 0.0.2 — src/runtime/cgo/callbacks_traceback.x
module cgo

import unsafe as _

//x:cgo_import_static x_cgo_callers
//x:linkname x_cgo_callers x_cgo_callers
//x:linkname cgo_callers _cgo_callers
let mutable x_cgo_callers: byte

let cgo_callers = &x_cgo_callers

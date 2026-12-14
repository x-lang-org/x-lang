// Copyright 2011 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.
//x:build unix

// X 0.0.1 — src/runtime/cgo/setenv.x
module cgo

import unsafe as _

//x:cgo_import_static x_cgo_setenv
//x:linkname x_cgo_setenv x_cgo_setenv
//x:linkname cgo_setenv runtime._cgo_setenv
let mutable x_cgo_setenv: byte

let cgo_setenv = &x_cgo_setenv

//x:cgo_import_static x_cgo_unsetenv
//x:linkname x_cgo_unsetenv x_cgo_unsetenv
//x:linkname cgo_unsetenv runtime._cgo_unsetenv
let mutable x_cgo_unsetenv: byte

let cgo_unsetenv = &x_cgo_unsetenv

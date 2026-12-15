// Copyright 2011 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.
//x:build unix

// X 0.0.3 — src/runtime/cx/setenv.x
module cx

import unsafe as _

//x:cx_import_static x_cx_setenv
//x:linkname x_cx_setenv x_cx_setenv
//x:linkname cx_setenv runtime._cx_setenv
let mutable x_cx_setenv: byte

let cx_setenv = &x_cx_setenv

//x:cx_import_static x_cx_unsetenv
//x:linkname x_cx_unsetenv x_cx_unsetenv
//x:linkname cx_unsetenv runtime._cx_unsetenv
let mutable x_cx_unsetenv: byte

let cx_unsetenv = &x_cx_unsetenv

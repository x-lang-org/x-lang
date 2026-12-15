// Copyright 2016 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.
//x:build darwin || linux

// X 0.0.3 — src/runtime/cx/callbacks_traceback.x
module cx

import unsafe as _

//x:cx_import_static x_cx_callers
//x:linkname x_cx_callers x_cx_callers
//x:linkname cx_callers _cx_callers
let mutable x_cx_callers: byte

let cx_callers = &x_cx_callers

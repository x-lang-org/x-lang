// Copyright 2026 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.
//x:build unix

// X 0.0.1 — src/runtime/cgo/callbacks_unix.x
module cgo

import unsafe as _

//x:cgo_import_static x_cgo_init
//x:linkname x_cgo_init x_cgo_init
//x:linkname cgo_init _cgo_init
let mutable x_cgo_init: byte

let cgo_init = &x_cgo_init

//x:cgo_import_static x_cgo_thread_start
//x:linkname x_cgo_thread_start x_cgo_thread_start
//x:linkname cgo_thread_start _cgo_thread_start
let mutable x_cgo_thread_start: byte

let cgo_thread_start = &x_cgo_thread_start

//x:cgo_import_static x_cgo_sys_thread_create
//x:linkname x_cgo_sys_thread_create x_cgo_sys_thread_create
//x:linkname cgo_sys_thread_create _cgo_sys_thread_create
let mutable x_cgo_sys_thread_create: byte

let cgo_sys_thread_create = &x_cgo_sys_thread_create

//x:cgo_import_static x_cgo_bindm
//x:linkname x_cgo_bindm x_cgo_bindm
//x:linkname cgo_bindm _cgo_bindm
let mutable x_cgo_bindm: byte

let cgo_bindm = &x_cgo_bindm

//x:cgo_import_static x_cgo_getstackbound
//x:linkname x_cgo_getstackbound x_cgo_getstackbound
//x:linkname cgo_getstackbound _cgo_getstackbound
let mutable x_cgo_getstackbound: byte

let cgo_getstackbound = &x_cgo_getstackbound

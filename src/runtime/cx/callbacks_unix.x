// Copyright 2026 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.
//x:build unix

// X 0.0.3 — src/runtime/cx/callbacks_unix.x
module cx

import unsafe as _

//x:cx_import_static x_cx_init
//x:linkname x_cx_init x_cx_init
//x:linkname cx_init _cx_init
let mutable x_cx_init: byte

let cx_init = &x_cx_init

//x:cx_import_static x_cx_thread_start
//x:linkname x_cx_thread_start x_cx_thread_start
//x:linkname cx_thread_start _cx_thread_start
let mutable x_cx_thread_start: byte

let cx_thread_start = &x_cx_thread_start

//x:cx_import_static x_cx_sys_thread_create
//x:linkname x_cx_sys_thread_create x_cx_sys_thread_create
//x:linkname cx_sys_thread_create _cx_sys_thread_create
let mutable x_cx_sys_thread_create: byte

let cx_sys_thread_create = &x_cx_sys_thread_create

//x:cx_import_static x_cx_bindm
//x:linkname x_cx_bindm x_cx_bindm
//x:linkname cx_bindm _cx_bindm
let mutable x_cx_bindm: byte

let cx_bindm = &x_cx_bindm

//x:cx_import_static x_cx_getstackbound
//x:linkname x_cx_getstackbound x_cx_getstackbound
//x:linkname cx_getstackbound _cx_getstackbound
let mutable x_cx_getstackbound: byte

let cx_getstackbound = &x_cx_getstackbound

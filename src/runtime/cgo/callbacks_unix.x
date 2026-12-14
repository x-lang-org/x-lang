// Copyright 2026 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.
//go:build unix

// Translated from go1.27.5 src/runtime/cgo/callbacks_unix.go
module cgo

import unsafe as _

//go:cgo_import_static x_cgo_init
//go:linkname x_cgo_init x_cgo_init
//go:linkname cgo_init _cgo_init
let mutable x_cgo_init: byte

let cgo_init = &x_cgo_init

//go:cgo_import_static x_cgo_thread_start
//go:linkname x_cgo_thread_start x_cgo_thread_start
//go:linkname cgo_thread_start _cgo_thread_start
let mutable x_cgo_thread_start: byte

let cgo_thread_start = &x_cgo_thread_start

//go:cgo_import_static x_cgo_sys_thread_create
//go:linkname x_cgo_sys_thread_create x_cgo_sys_thread_create
//go:linkname cgo_sys_thread_create _cgo_sys_thread_create
let mutable x_cgo_sys_thread_create: byte

let cgo_sys_thread_create = &x_cgo_sys_thread_create

//go:cgo_import_static x_cgo_bindm
//go:linkname x_cgo_bindm x_cgo_bindm
//go:linkname cgo_bindm _cgo_bindm
let mutable x_cgo_bindm: byte

let cgo_bindm = &x_cgo_bindm

//go:cgo_import_static x_cgo_getstackbound
//go:linkname x_cgo_getstackbound x_cgo_getstackbound
//go:linkname cgo_getstackbound _cgo_getstackbound
let mutable x_cgo_getstackbound: byte

let cgo_getstackbound = &x_cgo_getstackbound

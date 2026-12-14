// Copyright 2021 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.
//go:build asan

// Translated from go1.27.5 src/runtime/asan.go
module runtime

import internal.runtime.sys
import unsafe

//go:linkname a_san_read runtime.ASanRead
// Public address sanitizer API.
export function a_san_read(addr: unsafe::Pointer, len: integer) {
    let sp = sys::get_caller_sp()
    let pc = sys::get_caller_pc()
    doasanread(addr, len as uintptr, sp, pc)
}

//go:linkname a_san_write runtime.ASanWrite
export function a_san_write(addr: unsafe::Pointer, len: integer) {
    let sp = sys::get_caller_sp()
    let pc = sys::get_caller_pc()
    doasanwrite(addr, len as uintptr, sp, pc)
}

// Private interface for the runtime.
const ASANENABLED = true

const ASANENABLED_BIT = 1

//go:linkname asanread runtime.asanread
//go:nosplit
function asanread(addr: unsafe::Pointer, sz: uintptr) {
    let sp = sys::get_caller_sp()
    let pc = sys::get_caller_pc()
    doasanread(addr, sz, sp, pc)
}

//go:linkname asanwrite runtime.asanwrite
//go:nosplit
function asanwrite(addr: unsafe::Pointer, sz: uintptr) {
    let sp = sys::get_caller_sp()
    let pc = sys::get_caller_pc()
    doasanwrite(addr, sz, sp, pc)
}

//go:noescape
extern function doasanread(addr: unsafe::Pointer, sz: uintptr, sp: uintptr, pc: uintptr)

//go:noescape
extern function doasanwrite(addr: unsafe::Pointer, sz: uintptr, sp: uintptr, pc: uintptr)

//go:noescape
extern function asanunpoison(addr: unsafe::Pointer, sz: uintptr)

//go:noescape
extern function asanpoison(addr: unsafe::Pointer, sz: uintptr)

//go:noescape
extern function asanregisterglobals(addr: unsafe::Pointer, n: uintptr)

//go:noescape
extern function lsanregisterrootregion(addr: unsafe::Pointer, n: uintptr)

//go:noescape
extern function lsanunregisterrootregion(addr: unsafe::Pointer, n: uintptr)

extern function lsandoleakcheck()

//go:cgo_import_static __asan_read_go
//go:cgo_import_static __asan_write_go
//go:cgo_import_static __asan_unpoison_go
//go:cgo_import_static __asan_poison_go
//go:cgo_import_static __asan_register_globals_go
//go:cgo_import_static __lsan_register_root_region_go
//go:cgo_import_static __lsan_unregister_root_region_go
//go:cgo_import_static __lsan_do_leak_check_go

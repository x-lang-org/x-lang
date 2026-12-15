// Copyright 2021 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.
//x:build asan

// X 0.0.2 — src/runtime/asan.x
module runtime

import internal.runtime.sys
import unsafe

//x:linkname a_san_read runtime.ASanRead
// Public address sanitizer API.
export function a_san_read(addr: unsafe::Pointer, len: integer) {
    let sp = sys::get_caller_sp()
    let pc = sys::get_caller_pc()
    doasanread(addr, len as uintptr, sp, pc)
}

//x:linkname a_san_write runtime.ASanWrite
export function a_san_write(addr: unsafe::Pointer, len: integer) {
    let sp = sys::get_caller_sp()
    let pc = sys::get_caller_pc()
    doasanwrite(addr, len as uintptr, sp, pc)
}

// Private interface for the runtime.
const ASANENABLED = true

const ASANENABLED_BIT = 1

//x:linkname asanread runtime.asanread
//x:nosplit
function asanread(addr: unsafe::Pointer, sz: uintptr) {
    let sp = sys::get_caller_sp()
    let pc = sys::get_caller_pc()
    doasanread(addr, sz, sp, pc)
}

//x:linkname asanwrite runtime.asanwrite
//x:nosplit
function asanwrite(addr: unsafe::Pointer, sz: uintptr) {
    let sp = sys::get_caller_sp()
    let pc = sys::get_caller_pc()
    doasanwrite(addr, sz, sp, pc)
}

//x:noescape
extern function doasanread(addr: unsafe::Pointer, sz: uintptr, sp: uintptr, pc: uintptr)

//x:noescape
extern function doasanwrite(addr: unsafe::Pointer, sz: uintptr, sp: uintptr, pc: uintptr)

//x:noescape
extern function asanunpoison(addr: unsafe::Pointer, sz: uintptr)

//x:noescape
extern function asanpoison(addr: unsafe::Pointer, sz: uintptr)

//x:noescape
extern function asanregisterglobals(addr: unsafe::Pointer, n: uintptr)

//x:noescape
extern function lsanregisterrootregion(addr: unsafe::Pointer, n: uintptr)

//x:noescape
extern function lsanunregisterrootregion(addr: unsafe::Pointer, n: uintptr)

extern function lsandoleakcheck()

//x:cgo_import_static __asan_read_go
//x:cgo_import_static __asan_write_go
//x:cgo_import_static __asan_unpoison_go
//x:cgo_import_static __asan_poison_go
//x:cgo_import_static __asan_register_globals_go
//x:cgo_import_static __lsan_register_root_region_go
//x:cgo_import_static __lsan_unregister_root_region_go
//x:cgo_import_static __lsan_do_leak_check_go

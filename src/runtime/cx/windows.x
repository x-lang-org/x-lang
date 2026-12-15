// Copyright 2025 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.
//x:build windows

// X 0.0.3 — src/runtime/cx/windows.x
module cx

import unsafe

// cx_stub_export is only used to ensure there's at least one symbol
// in the .def file passed to the external linker.
// If there are no exported symbols, the unfortunate behavior of
// the binutils linker is to also strip the relocations table,
// resulting in non-PIE binary. The other option is the
// --export-all-symbols flag, but we don't need to export all symbols
// and this may overflow the export table (#40795).
// See https://sourceware.org/bugzilla/show_bug.cgi?id=19011
//x:cx_export_static _cx_stub_export
//x:linkname cx_stub_export _cx_stub_export
let mutable cx_stub_export: uintptr

//x:linkname cx_init _cx_init
let mutable cx_init: unsafe::Pointer

//x:linkname cx_thread_start _cx_thread_start
let mutable cx_thread_start: unsafe::Pointer

//x:linkname cx_sys_thread_create _cx_sys_thread_create
let mutable cx_sys_thread_create: unsafe::Pointer

//x:linkname cx_bindm _cx_bindm
let mutable cx_bindm: unsafe::Pointer

//x:linkname cx_getstackbound _cx_getstackbound
let mutable cx_getstackbound: unsafe::Pointer

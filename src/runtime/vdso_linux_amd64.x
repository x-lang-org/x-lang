// Copyright 2012 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// X 0.0.1 — src/runtime/vdso_linux_amd64.x
module runtime

import unsafe as _

// VDSO_ARRAY_MAX is the byte-size of a maximally sized array on this architecture.
// See cmd/compile/internal/amd64/galign.go arch.MAXWIDTH initialization.
const VDSO_ARRAY_MAX = (1 << 50) - 1

//x:linkname vdso_linux_version runtime.vdsoLinuxVersion
let mutable vdso_linux_version = VdsoVersionKey { version: "LINUX_2.6", ver_hash: 0x3ae75f6 }

//x:linkname vdso_symbol_keys_inner runtime.vdsoSymbolKeys
let vdso_symbol_keys_inner: [VdsoSymbolKey] = [VdsoSymbolKey {
    name_field: "__vdso_gettimeofday",
    sym_hash_field: 0x315ca59,
    gnu_hash_field: 0xb01bca00,
    ptr: &vdso_gettimeofday_sym,
}, VdsoSymbolKey {
    name_field: "__vdso_clock_gettime",
    sym_hash_field: 0xd35ec75,
    gnu_hash_field: 0x6e43a318,
    ptr: &vdso_clockgettime_sym,
}, VdsoSymbolKey {
    name_field: "__vdso_getrandom",
    sym_hash_field: 0x25425d,
    gnu_hash_field: 0x84a559bf,
    ptr: &vdso_getrandom_sym,
}]

let mutable vdso_gettimeofday_sym: uintptr

let mutable vdso_clockgettime_sym: uintptr

//x:linkname vdso_getrandom_sym runtime.vdsoGetrandomSym
let mutable vdso_getrandom_sym: uintptr

//x:linkname vdso_gettimeofday_sym runtime.vdsoGettimeofdaySym

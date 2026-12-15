// Copyright 2022 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.
//x:build linux && loong64

// X 0.0.2 — src/runtime/vdso_linux_loong64.x
module runtime

import unsafe as _

// VDSO_ARRAY_MAX is the byte-size of a maximally sized array on this architecture.
// See cmd/compile/internal/loong64/galign.go arch.MAXWIDTH initialization.
const VDSO_ARRAY_MAX = (1 << 50) - 1

//x:linkname vdso_linux_version runtime.vdsoLinuxVersion
// not currently described in manpages as of May 2022, but will eventually
// appear
// when that happens, see man 7 vdso : loongarch
let mutable vdso_linux_version = VdsoVersionKey { version: "LINUX_5.10", ver_hash: 0xae78f70 }

//x:linkname vdso_symbol_keys_inner runtime.vdsoSymbolKeys
let vdso_symbol_keys_inner: [VdsoSymbolKey] = [VdsoSymbolKey {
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

//x:linkname vdso_clockgettime_sym runtime.vdsoClockgettimeSym
let mutable vdso_clockgettime_sym: uintptr

//x:linkname vdso_getrandom_sym runtime.vdsoGetrandomSym
let mutable vdso_getrandom_sym: uintptr

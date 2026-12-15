// Copyright 2018 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.
//x:build linux && (ppc64 || ppc64le)

// X 0.0.3 — src/runtime/vdso_linux_ppc64x.x
module runtime

import unsafe as _

// VDSO_ARRAY_MAX is the byte-size of a maximally sized array on this architecture.
// See cmd/compile/internal/ppc64/galign.go arch.MAXWIDTH initialization.
const VDSO_ARRAY_MAX = (1 << 50) - 1

//x:linkname vdso_linux_version runtime.vdsoLinuxVersion
let mutable vdso_linux_version = VdsoVersionKey { version: "LINUX_2.6.15", ver_hash: 0x75fcba5 }

//x:linkname vdso_symbol_keys_inner runtime.vdsoSymbolKeys
let vdso_symbol_keys_inner: [VdsoSymbolKey] = [VdsoSymbolKey {
    name_field: "__kernel_clock_gettime",
    sym_hash_field: 0xb0cd725,
    gnu_hash_field: 0xdfa941fd,
    ptr: &vdso_clockgettime_sym,
}, VdsoSymbolKey {
    name_field: "__kernel_getrandom",
    sym_hash_field: 0x9800c0d,
    gnu_hash_field: 0x540d4e24,
    ptr: &vdso_getrandom_sym,
}]

//x:linkname vdso_clockgettime_sym runtime.vdsoClockgettimeSym
let mutable vdso_clockgettime_sym: uintptr

//x:linkname vdso_getrandom_sym runtime.vdsoGetrandomSym
let mutable vdso_getrandom_sym: uintptr

// Copyright 2012 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// Translated from go1.27.5 src/runtime/vdso_linux_amd64.go
module runtime

import unsafe as _

// VDSO_ARRAY_MAX is the byte-size of a maximally sized array on this architecture.
// See cmd/compile/internal/amd64/galign.go arch.MAXWIDTH initialization.
const VDSO_ARRAY_MAX = (1 << 50) - 1

//go:linkname vdso_linux_version runtime.vdsoLinuxVersion
let mutable vdso_linux_version = VdsoVersionKey { version: "LINUX_2.6", ver_hash: 0x3ae75f6 }

//go:linkname vdso_symbol_keys runtime.vdsoSymbolKeys
let vdso_symbol_keys: [VdsoSymbolKey] = [VdsoSymbolKey { name: "__vdso_gettimeofday", sym_hash: 0x315ca59, gnu_hash: 0xb01bca00, ptr: &vdso_gettimeofday_sym }, VdsoSymbolKey { name: "__vdso_clock_gettime", sym_hash: 0xd35ec75, gnu_hash: 0x6e43a318, ptr: &vdso_clockgettime_sym }, VdsoSymbolKey { name: "__vdso_getrandom", sym_hash: 0x25425d, gnu_hash: 0x84a559bf, ptr: &vdso_getrandom_sym }]

let mutable vdso_gettimeofday_sym: uintptr

let mutable vdso_clockgettime_sym: uintptr

//go:linkname vdso_getrandom_sym runtime.vdsoGetrandomSym
let mutable vdso_getrandom_sym: uintptr

//go:linkname vdso_gettimeofday_sym runtime.vdsoGettimeofdaySym

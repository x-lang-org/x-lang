// Copyright 2022 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.
//go:build linux && loong64

// Translated from go1.27.5 src/runtime/vdso_linux_loong64.go
module runtime

import unsafe as _

// VDSO_ARRAY_MAX is the byte-size of a maximally sized array on this architecture.
// See cmd/compile/internal/loong64/galign.go arch.MAXWIDTH initialization.
const VDSO_ARRAY_MAX = (1 << 50) - 1

//go:linkname vdso_linux_version runtime.vdsoLinuxVersion
// not currently described in manpages as of May 2022, but will eventually
// appear
// when that happens, see man 7 vdso : loongarch
let mutable vdso_linux_version = VdsoVersionKey { version: "LINUX_5.10", ver_hash: 0xae78f70 }

//go:linkname vdso_symbol_keys runtime.vdsoSymbolKeys
let vdso_symbol_keys: [VdsoSymbolKey] = [VdsoSymbolKey { name: "__vdso_clock_gettime", sym_hash: 0xd35ec75, gnu_hash: 0x6e43a318, ptr: &vdso_clockgettime_sym }, VdsoSymbolKey { name: "__vdso_getrandom", sym_hash: 0x25425d, gnu_hash: 0x84a559bf, ptr: &vdso_getrandom_sym }]

//go:linkname vdso_clockgettime_sym runtime.vdsoClockgettimeSym
let mutable vdso_clockgettime_sym: uintptr

//go:linkname vdso_getrandom_sym runtime.vdsoGetrandomSym
let mutable vdso_getrandom_sym: uintptr

// Copyright 2021 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.
//go:build linux && s390x

// Translated from go1.27.5 src/runtime/vdso_linux_s390x.go
module runtime

import unsafe as _

// VDSO_ARRAY_MAX is the byte-size of a maximally sized array on this architecture.
// See cmd/compile/internal/s390x/galign.go arch.MAXWIDTH initialization.
const VDSO_ARRAY_MAX = (1 << 50) - 1

//go:linkname vdso_linux_version runtime.vdsoLinuxVersion
let mutable vdso_linux_version = VdsoVersionKey { version: "LINUX_2.6.29", ver_hash: 0x75fcbb9 }

//go:linkname vdso_symbol_keys runtime.vdsoSymbolKeys
let vdso_symbol_keys: [VdsoSymbolKey] = [VdsoSymbolKey { name: "__kernel_clock_gettime", sym_hash: 0xb0cd725, gnu_hash: 0xdfa941fd, ptr: &vdso_clockgettime_sym }, VdsoSymbolKey { name: "__kernel_getrandom", sym_hash: 0x9800c0d, gnu_hash: 0x540d4e24, ptr: &vdso_getrandom_sym }]

//go:linkname vdso_clockgettime_sym runtime.vdsoClockgettimeSym
let mutable vdso_clockgettime_sym: uintptr

//go:linkname vdso_getrandom_sym runtime.vdsoGetrandomSym
let mutable vdso_getrandom_sym: uintptr

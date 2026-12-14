// Copyright 2018 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// Translated from go1.27.5 src/runtime/vdso_linux_arm.go
module runtime

// VDSO_ARRAY_MAX is the byte-size of a maximally sized array on this architecture.
// See cmd/compile/internal/arm/galign.go arch.MAXWIDTH initialization, but must also
// be constrained to max +ve int.
const VDSO_ARRAY_MAX = (1 << 31) - 1

let mutable vdso_linux_version = VdsoVersionKey { version: "LINUX_2.6", ver_hash: 0x3ae75f6 }

let vdso_symbol_keys: [VdsoSymbolKey] = [VdsoSymbolKey { name: "__vdso_clock_gettime", sym_hash: 0xd35ec75, gnu_hash: 0x6e43a318, ptr: &vdso_clockgettime_sym }]

// initialize to fall back to syscall
let mutable vdso_clockgettime_sym: uintptr = 0

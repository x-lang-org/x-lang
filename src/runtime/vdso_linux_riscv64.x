// Copyright 2021 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// X 0.0.1 — src/runtime/vdso_linux_riscv64.x
module runtime

import unsafe as _

// VDSO_ARRAY_MAX is the byte-size of a maximally sized array on this architecture.
// See cmd/compile/internal/riscv64/galign.go arch.MAXWIDTH initialization.
const VDSO_ARRAY_MAX = (1 << 50) - 1

//x:linkname vdso_linux_version runtime.vdsoLinuxVersion
// key and version at man 7 vdso : riscv
let mutable vdso_linux_version = VdsoVersionKey { version: "LINUX_4.15", ver_hash: 0xae77f75 }

//x:linkname vdso_symbol_keys_inner runtime.vdsoSymbolKeys
let vdso_symbol_keys_inner: [VdsoSymbolKey] = [VdsoSymbolKey {
    name_field: "__vdso_clock_gettime",
    sym_hash_field: 0xd35ec75,
    gnu_hash_field: 0x6e43a318,
    ptr: &vdso_clockgettime_sym,
}]

//x:linkname vdso_clockgettime_sym runtime.vdsoClockgettimeSym
// initialize to fall back to syscall
let mutable vdso_clockgettime_sym: uintptr = 0

// Copyright 2025 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.
//go:build linux && (386 || amd64 || arm || arm64 || loong64 || mips64 || mips64le || ppc64 || ppc64le || riscv64 || s390x)

// Translated from go1.27.5 src/runtime/export_vdso_linux_test.go
module runtime

import unsafe as _

export type VDSOSymbolKey = VdsoSymbolKey

export function (v: VDSOSymbolKey).name() -> string {
    return v.name_field
}

export function (v: VDSOSymbolKey).sym_hash() -> uint32 {
    return v.sym_hash_field
}

export function (v: VDSOSymbolKey).gnu_hash() -> uint32 {
    return v.gnu_hash_field
}

//go:linkname vdso_symbol_keys runtime.VDSOSymbolKeys
export function vdso_symbol_keys() -> [VDSOSymbolKey] {
    let mutable keys = ([VDSOSymbolKey])::with_capacity(vdso_symbol_keys_inner.length())
    for k in vdso_symbol_keys_inner {
        keys = keys.appending(k as VDSOSymbolKey)
    }
    return keys
}

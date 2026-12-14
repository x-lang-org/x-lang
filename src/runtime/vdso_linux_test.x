// Copyright 2025 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.
//go:build linux && (386 || amd64 || arm || arm64 || loong64 || mips64 || mips64le || ppc64 || ppc64le || riscv64 || s390x)

// Translated from go1.27.5 src/runtime/vdso_linux_test.go
module runtime_test

import runtime
import testing
import unsafe as _

//go:linkname gnu_hash runtime.gnuHash
// DT_GNU_HASH hash function.
function gnu_hash(s: string) -> uint32 {
    let mutable h = 5381 as uint32
    for r in s {
        h = (h << 5) + h + (r as uint32)
    }
    return h
}

//go:linkname sym_hash runtime.symHash
// DT_HASH hash function.
function sym_hash(s: string) -> uint32 {
    let mutable h: uint32 = 0
    let mutable g: uint32 = 0
    for r in s {
        h = (h << 4) + (r as uint32)
        g = h & 0xf0000000
        if g != 0 {
            h ^= g >> 24
        }
        h &= ~g
    }
    return h
}

//go:linkname test_vdso_hash runtime.TestVDSOHash
export function test_vdso_hash(mutable t: &testing::T) {
    for (_, sym) in runtime::vdso_symbol_keys() {
        let name = sym.name()
        t.run(name, function(mutable t: &testing::T) {
            let mutable want = sym_hash(name)
            if sym.sym_hash() != want {
                t.errorf("SymHash got %#x want %#x", sym.sym_hash(), want)
            }
            want = gnu_hash(name)
            if sym.gnu_hash() != want {
                t.errorf("GNUHash got %#x want %#x", sym.gnu_hash(), want)
            }
        })
    }
}

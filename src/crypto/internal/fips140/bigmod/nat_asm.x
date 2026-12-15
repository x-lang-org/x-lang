// Copyright 2023 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.
//x:build !purego && (386 || amd64 || arm || arm64 || loong64 || ppc64 || ppc64le || riscv64 || s390x)

// X 0.0.3 — src/crypto/internal/fips140/bigmod/nat_asm.x
module bigmod

import crypto.internal.fips140deps.cpu
import crypto.internal.impl
import unsafe as _

//x:linkname support_adx crypto/internal/fips140/bigmod.supportADX
let mutable support_adx = cpu::x86_has_adx and cpu::x86_has_bmi2

function init() {
    if cpu::AMD64 {
        impl::register("aes", "ADX", &support_adx)
    }
}

//x:linkname add_mul_vvw1024 crypto/internal/fips140/bigmod.addMulVVW1024
//x:noescape
extern function add_mul_vvw1024(z: &uint, x: &uint, y: uint) -> uint

//x:linkname add_mul_vvw1536 crypto/internal/fips140/bigmod.addMulVVW1536
//x:noescape
extern function add_mul_vvw1536(z: &uint, x: &uint, y: uint) -> uint

//x:linkname add_mul_vvw2048 crypto/internal/fips140/bigmod.addMulVVW2048
//x:noescape
extern function add_mul_vvw2048(z: &uint, x: &uint, y: uint) -> uint

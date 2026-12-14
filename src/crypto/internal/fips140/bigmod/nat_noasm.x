// Copyright 2023 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.
//go:build purego || !(386 || amd64 || arm || arm64 || loong64 || ppc64 || ppc64le || riscv64 || s390x || wasm)

// Translated from go1.27.5 src/crypto/internal/fips140/bigmod/nat_noasm.go
module bigmod

import unsafe

//go:linkname add_mul_vvw1024 crypto/internal/fips140/bigmod.addMulVVW1024
function add_mul_vvw1024(z: &uint, x: &uint, y: uint) -> uint {
    return add_mul_vvw(unsafe::slice(z, 1024 / w), unsafe::slice(x, 1024 / w), y)
}

//go:linkname add_mul_vvw1536 crypto/internal/fips140/bigmod.addMulVVW1536
function add_mul_vvw1536(z: &uint, x: &uint, y: uint) -> uint {
    return add_mul_vvw(unsafe::slice(z, 1536 / w), unsafe::slice(x, 1536 / w), y)
}

//go:linkname add_mul_vvw2048 crypto/internal/fips140/bigmod.addMulVVW2048
function add_mul_vvw2048(z: &uint, x: &uint, y: uint) -> uint {
    return add_mul_vvw(unsafe::slice(z, 2048 / w), unsafe::slice(x, 2048 / w), y)
}

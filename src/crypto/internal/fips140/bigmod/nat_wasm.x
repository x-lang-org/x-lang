// Copyright 2024 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.
//go:build !purego

// Translated from go1.27.5 src/crypto/internal/fips140/bigmod/nat_wasm.go
module bigmod

import unsafe

function idx(x: &uint, i: uintptr) -> &uint {
    return ((x as unsafe::Pointer as uintptr) + i * 8) as unsafe::Pointer as &uint
}

//go:linkname add_mul_vvw_wasm crypto/internal/fips140/bigmod.addMulVVWWasm
function add_mul_vvw_wasm(z: &uint, x: &uint, y: uint, n: uintptr) -> uint {
    let mutable carry: uint = 0
    const MASK32 = (1 << 32) - 1
    let y0 = y & MASK32
    let y1 = y >> 32
    {
        let mutable i: uintptr = 0
        while i < n {
            let xi = *idx(x, i)
            let x0 = xi & MASK32
            let x1 = xi >> 32
            let zi = *idx(z, i)
            let z0 = zi & MASK32
            let z1 = zi >> 32
            let c0 = carry & MASK32
            let c1 = carry >> 32
            let w00 = x0 * y0 + z0 + c0
            let l00 = w00 & MASK32
            let h00 = w00 >> 32
            let w01 = x0 * y1 + z1 + h00
            let l01 = w01 & MASK32
            let h01 = w01 >> 32
            let w10 = x1 * y0 + c1 + l01
            let h10 = w10 >> 32
            carry = x1 * y1 + h10 + h01
            *idx(z, i) = (w10 << 32) + l00
            i += 1
        }
    }
    return carry
}

//go:linkname add_mul_vvw1024 crypto/internal/fips140/bigmod.addMulVVW1024
function add_mul_vvw1024(z: &uint, x: &uint, y: uint) -> uint {
    return add_mul_vvw_wasm(z, x, y, 1024 / W)
}

//go:linkname add_mul_vvw1536 crypto/internal/fips140/bigmod.addMulVVW1536
function add_mul_vvw1536(z: &uint, x: &uint, y: uint) -> uint {
    return add_mul_vvw_wasm(z, x, y, 1536 / W)
}

//go:linkname add_mul_vvw2048 crypto/internal/fips140/bigmod.addMulVVW2048
function add_mul_vvw2048(z: &uint, x: &uint, y: uint) -> uint {
    return add_mul_vvw_wasm(z, x, y, 2048 / W)
}

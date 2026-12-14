// Copyright 2010 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.
//go:build !math_big_pure_go
//go:generate go test ./internal/asmgen -generate

// Translated from go1.27.5 src/math/big/arith_decl.go
module big

import unsafe as _

// add_vv should be an internal detail,
// but widely used packages access it using linkname.
// Notable members of the hall of shame include:
// - github.com/remyoudompheng/bigfft
// Do not remove or change the type signature.
// See go.dev/issue/67401.
//go:linkname add_vv math/big.addVV
//go:noescape
extern function add_vv(z: [Word], x: [Word], y: [Word]) -> Word

// sub_vv should be an internal detail,
// but widely used packages access it using linkname.
// Notable members of the hall of shame include:
// - github.com/remyoudompheng/bigfft
// Do not remove or change the type signature.
// See go.dev/issue/67401.
//go:linkname sub_vv math/big.subVV
//go:noescape
extern function sub_vv(z: [Word], x: [Word], y: [Word]) -> Word

// shl_vu should be an internal detail (and a stale one at that),
// but widely used packages access it using linkname.
// Notable members of the hall of shame include:
// - github.com/remyoudompheng/bigfft
// Do not remove or change the type signature.
// See go.dev/issue/67401.
//go:linkname shl_vu math/big.shlVU
function shl_vu(z: [Word], x: [Word], s: uint) -> Word {
    if s == 0 {
        z.copy_from(x)
        return 0
    }
    return lsh_vu(z, x, s)
}

//go:linkname lsh_vu math/big.lshVU
// lsh_vu sets z = x<<s, returning the high bits c. 1 ≤ s ≤ _B-1.
//go:noescape
extern function lsh_vu(z: [Word], x: [Word], s: uint) -> Word

//go:linkname rsh_vu math/big.rshVU
// rsh_vu sets z = x>>s, returning the low bits c. 1 ≤ s ≤ _B-1.
//go:noescape
extern function rsh_vu(z: [Word], x: [Word], s: uint) -> Word

// mul_add_vww should be an internal detail,
// but widely used packages access it using linkname.
// Notable members of the hall of shame include:
// - github.com/remyoudompheng/bigfft
// Do not remove or change the type signature.
// See go.dev/issue/67401.
//go:linkname mul_add_vww math/big.mulAddVWW
//go:noescape
extern function mul_add_vww(z: [Word], x: [Word], m: Word, a: Word) -> Word

// add_mul_vvw should be an internal detail (and a stale one at that),
// but widely used packages access it using linkname.
// Notable members of the hall of shame include:
// - github.com/remyoudompheng/bigfft
// Do not remove or change the type signature.
// See go.dev/issue/67401.
//go:linkname add_mul_vvw math/big.addMulVVW
function add_mul_vvw(z: [Word], x: [Word], y: Word) -> Word {
    return add_mul_vvww(z, z, x, y, 0)
}

//go:linkname add_mul_vvww math/big.addMulVVWW
// add_mul_vvww sets z = x+y*m+a.
//go:noescape
extern function add_mul_vvww(z: [Word], x: [Word], y: [Word], m: Word, a: Word) -> Word

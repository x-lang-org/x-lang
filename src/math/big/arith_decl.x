// Copyright 2010 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.
//x:build !math_big_pure_go
//x:generate go test ./internal/asmgen -generate

// X 0.0.2 — src/math/big/arith_decl.x
module big

import unsafe as _

// add_vv should be an internal detail,
// but widely used packages access it using linkname.
// Notable members of the hall of shame include:
// - github.com/remyoudompheng/bigfft
// Do not remove or change the type signature.
// See go.dev/issue/67401.
//x:linkname add_vv math/big.addVV
//x:noescape
extern function add_vv(z: [Word], x: [Word], y: [Word]) -> Word

// sub_vv should be an internal detail,
// but widely used packages access it using linkname.
// Notable members of the hall of shame include:
// - github.com/remyoudompheng/bigfft
// Do not remove or change the type signature.
// See go.dev/issue/67401.
//x:linkname sub_vv math/big.subVV
//x:noescape
extern function sub_vv(z: [Word], x: [Word], y: [Word]) -> Word

// shl_vu should be an internal detail (and a stale one at that),
// but widely used packages access it using linkname.
// Notable members of the hall of shame include:
// - github.com/remyoudompheng/bigfft
// Do not remove or change the type signature.
// See go.dev/issue/67401.
//x:linkname shl_vu math/big.shlVU
function shl_vu(z: [Word], x: [Word], s: uint) -> Word {
    if s == 0 {
        z.copy_from(x)
        return 0
    }
    return lsh_vu(z, x, s)
}

//x:linkname lsh_vu math/big.lshVU
// lsh_vu sets z = x<<s, returning the high bits c. 1 ≤ s ≤ _B-1.
//x:noescape
extern function lsh_vu(z: [Word], x: [Word], s: uint) -> Word

//x:linkname rsh_vu math/big.rshVU
// rsh_vu sets z = x>>s, returning the low bits c. 1 ≤ s ≤ _B-1.
//x:noescape
extern function rsh_vu(z: [Word], x: [Word], s: uint) -> Word

// mul_add_vww should be an internal detail,
// but widely used packages access it using linkname.
// Notable members of the hall of shame include:
// - github.com/remyoudompheng/bigfft
// Do not remove or change the type signature.
// See go.dev/issue/67401.
//x:linkname mul_add_vww math/big.mulAddVWW
//x:noescape
extern function mul_add_vww(z: [Word], x: [Word], m: Word, a: Word) -> Word

// add_mul_vvw should be an internal detail (and a stale one at that),
// but widely used packages access it using linkname.
// Notable members of the hall of shame include:
// - github.com/remyoudompheng/bigfft
// Do not remove or change the type signature.
// See go.dev/issue/67401.
//x:linkname add_mul_vvw math/big.addMulVVW
function add_mul_vvw(z: [Word], x: [Word], y: Word) -> Word {
    return add_mul_vvww(z, z, x, y, 0)
}

//x:linkname add_mul_vvww math/big.addMulVVWW
// add_mul_vvww sets z = x+y*m+a.
//x:noescape
extern function add_mul_vvww(z: [Word], x: [Word], y: [Word], m: Word, a: Word) -> Word

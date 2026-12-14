// Copyright 2015 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.
//go:build math_big_pure_go

// Translated from go1.27.5 src/math/big/arith_decl_pure.go
module big

import unsafe as _

//go:linkname add_vv math/big.addVV
function add_vv(z: [Word], x: [Word], y: [Word]) -> Word {
    return add_vv_g(z, x, y)
}

//go:linkname sub_vv math/big.subVV
function sub_vv(z: [Word], x: [Word], y: [Word]) -> Word {
    return sub_vv_g(z, x, y)
}

//go:linkname lsh_vu math/big.lshVU
function lsh_vu(z: [Word], x: [Word], s: uint) -> Word {
    return lsh_vu_g(z, x, s)
}

//go:linkname rsh_vu math/big.rshVU
function rsh_vu(z: [Word], x: [Word], s: uint) -> Word {
    return rsh_vu_g(z, x, s)
}

//go:linkname mul_add_vww math/big.mulAddVWW
function mul_add_vww(z: [Word], x: [Word], y: Word, r: Word) -> Word {
    return mul_add_vww_g(z, x, y, r)
}

//go:linkname add_mul_vvww math/big.addMulVVWW
function add_mul_vvww(z: [Word], x: [Word], y: [Word], m: Word, a: Word) -> Word {
    return add_mul_vvww_g(z, x, y, m, a)
}

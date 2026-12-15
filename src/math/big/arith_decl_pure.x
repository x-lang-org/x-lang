// Copyright 2015 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.
//x:build math_big_pure_go

// X 0.0.3 — src/math/big/arith_decl_pure.x
module big

import unsafe as _

//x:linkname add_vv math/big.addVV
function add_vv(z: [Word], x: [Word], y: [Word]) -> Word {
    return add_vv_g(z, x, y)
}

//x:linkname sub_vv math/big.subVV
function sub_vv(z: [Word], x: [Word], y: [Word]) -> Word {
    return sub_vv_g(z, x, y)
}

//x:linkname lsh_vu math/big.lshVU
function lsh_vu(z: [Word], x: [Word], s: uint) -> Word {
    return lsh_vu_g(z, x, s)
}

//x:linkname rsh_vu math/big.rshVU
function rsh_vu(z: [Word], x: [Word], s: uint) -> Word {
    return rsh_vu_g(z, x, s)
}

//x:linkname mul_add_vww math/big.mulAddVWW
function mul_add_vww(z: [Word], x: [Word], y: Word, r: Word) -> Word {
    return mul_add_vww_g(z, x, y, r)
}

//x:linkname add_mul_vvww math/big.addMulVVWW
function add_mul_vvww(z: [Word], x: [Word], y: [Word], m: Word, a: Word) -> Word {
    return add_mul_vvww_g(z, x, y, m, a)
}

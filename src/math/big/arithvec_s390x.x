// Copyright 2016 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.
//x:build !math_big_pure_go

// X 0.0.1 — src/math/big/arithvec_s390x.x
module big

import internal.cpu
import unsafe as _

//x:linkname has_vx math/big.hasVX
let has_vx = cpu::s390_x.has_vx

//x:linkname add_v_vvec math/big.addVVvec
extern function add_v_vvec(z: [Word], x: [Word], y: [Word]) -> Word

//x:linkname sub_v_vvec math/big.subVVvec
extern function sub_v_vvec(z: [Word], x: [Word], y: [Word]) -> Word

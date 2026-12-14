// Copyright 2016 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.
//go:build !math_big_pure_go

// Translated from go1.27.5 src/math/big/arithvec_s390x.go
module big

import internal.cpu
import unsafe as _

//go:linkname has_vx math/big.hasVX
let has_vx = cpu::s390_x.has_vx

//go:linkname add_v_vvec math/big.addVVvec
extern function add_v_vvec(z: [Word], x: [Word], y: [Word]) -> Word

//go:linkname sub_v_vvec math/big.subVVvec
extern function sub_v_vvec(z: [Word], x: [Word], y: [Word]) -> Word

// Copyright 2017 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.
//x:build !math_big_pure_go

// X 0.0.1 — src/math/big/arith_amd64.x
module big

import internal.cpu
import unsafe as _

//x:linkname has_adx math/big.hasADX
let has_adx = cpu::x86.has_adx and cpu::x86.has_bmi2

// Copyright 2017 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.
//go:build !math_big_pure_go

// Translated from go1.27.5 src/math/big/arith_amd64.go
module big

import internal.cpu
import unsafe as _

//go:linkname has_adx math/big.hasADX
let has_adx = cpu::x86.has_adx and cpu::x86.has_bmi2

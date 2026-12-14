// Copyright 2021 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.
//go:build arm64 || loong64 || riscv64

// Translated from go1.27.5 src/math/exp2_asm.go
module math

import unsafe as _

const HAVE_ARCH_EXP2 = true

//go:linkname arch_exp2 math.archExp2
extern function arch_exp2(x: float) -> float

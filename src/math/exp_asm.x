// Copyright 2021 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.
//x:build amd64 || arm64 || loong64 || riscv64 || s390x

// X 0.0.1 — src/math/exp_asm.x
module math

import unsafe as _

const HAVE_ARCH_EXP = true

//x:linkname arch_exp math.archExp
extern function arch_exp(x: float) -> float

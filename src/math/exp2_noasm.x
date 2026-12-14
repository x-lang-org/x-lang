// Copyright 2021 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.
//x:build !arm64 && !loong64 && !riscv64

// X 0.0.1 — src/math/exp2_noasm.x
module math

import unsafe as _

const HAVE_ARCH_EXP2 = false

//x:linkname arch_exp2 math.archExp2
function arch_exp2(x: float) -> float {
    panic("not implemented")
}

// Copyright 2021 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.
//go:build !amd64 && !arm64 && !loong64 && !riscv64 && !s390x

// Translated from go1.27.5 src/math/exp_noasm.go
module math

import unsafe as _

const HAVE_ARCH_EXP = false

//go:linkname arch_exp math.archExp
function arch_exp(x: float) -> float {
    panic("not implemented")
}

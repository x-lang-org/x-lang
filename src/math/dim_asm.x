// Copyright 2021 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.
//x:build amd64 || arm64 || loong64 || riscv64 || s390x

// X 0.0.1 — src/math/dim_asm.x
module math

import unsafe as _

const HAVE_ARCH_MAX = true

//x:linkname arch_max math.archMax
extern function arch_max(x: float, y: float) -> float

const HAVE_ARCH_MIN = true

//x:linkname arch_min math.archMin
extern function arch_min(x: float, y: float) -> float

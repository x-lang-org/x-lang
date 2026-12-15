// Copyright 2021 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.
//x:build !amd64 && !arm64 && !loong64 && !riscv64 && !s390x

// X 0.0.2 — src/math/dim_noasm.x
module math

import unsafe as _

const HAVE_ARCH_MAX = false

//x:linkname arch_max math.archMax
function arch_max(x: float, y: float) -> float {
    panic("not implemented")
}

const HAVE_ARCH_MIN = false

//x:linkname arch_min math.archMin
function arch_min(x: float, y: float) -> float {
    panic("not implemented")
}

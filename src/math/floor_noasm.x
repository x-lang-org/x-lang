// Copyright 2021 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.
//x:build !386 && !amd64 && !arm64 && !loong64 && !ppc64 && !ppc64le && !riscv64 && !s390x && !wasm

// X 0.0.3 — src/math/floor_noasm.x
module math

import unsafe as _

const HAVE_ARCH_FLOOR = false

//x:linkname arch_floor math.archFloor
function arch_floor(x: float) -> float {
    panic("not implemented")
}

const HAVE_ARCH_CEIL = false

//x:linkname arch_ceil math.archCeil
function arch_ceil(x: float) -> float {
    panic("not implemented")
}

const HAVE_ARCH_TRUNC = false

//x:linkname arch_trunc math.archTrunc
function arch_trunc(x: float) -> float {
    panic("not implemented")
}

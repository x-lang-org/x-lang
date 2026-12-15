// Copyright 2021 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.
//x:build 386 || amd64 || arm64 || loong64 || ppc64 || ppc64le || riscv64 || s390x || wasm

// X 0.0.2 — src/math/floor_asm.x
module math

import unsafe as _

const HAVE_ARCH_FLOOR = true

//x:linkname arch_floor math.archFloor
extern function arch_floor(x: float) -> float

const HAVE_ARCH_CEIL = true

//x:linkname arch_ceil math.archCeil
extern function arch_ceil(x: float) -> float

const HAVE_ARCH_TRUNC = true

//x:linkname arch_trunc math.archTrunc
extern function arch_trunc(x: float) -> float

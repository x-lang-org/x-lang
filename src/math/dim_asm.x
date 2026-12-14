// Copyright 2021 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.
//go:build amd64 || arm64 || loong64 || riscv64 || s390x

// Translated from go1.27.5 src/math/dim_asm.go
module math

import unsafe as _

const HAVE_ARCH_MAX = true

//go:linkname arch_max math.archMax
extern function arch_max(x: float, y: float) -> float

const HAVE_ARCH_MIN = true

//go:linkname arch_min math.archMin
extern function arch_min(x: float, y: float) -> float

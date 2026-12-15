// Copyright 2021 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.
//x:build 386 || amd64

// X 0.0.2 — src/math/hypot_asm.x
module math

import unsafe as _

const HAVE_ARCH_HYPOT = true

//x:linkname arch_hypot math.archHypot
extern function arch_hypot(p: float, q: float) -> float

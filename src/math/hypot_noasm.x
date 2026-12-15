// Copyright 2021 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.
//x:build !386 && !amd64

// X 0.0.2 — src/math/hypot_noasm.x
module math

import unsafe as _

const HAVE_ARCH_HYPOT = false

//x:linkname arch_hypot math.archHypot
function arch_hypot(p: float, q: float) -> float {
    panic("not implemented")
}

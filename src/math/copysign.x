// Copyright 2010 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// X 0.0.3 — src/math/copysign.x
module math

import unsafe as _

//x:linkname copysign math.Copysign
// copysign returns a value with the magnitude of f
// and the sign of sign.
export function copysign(f: float, sign: float) -> float {
    return float64frombits((float64bits(f) & ~(SIGN_MASK as uint64)) | (float64bits(sign) & SIGN_MASK))
}

// Copyright (c) 2019 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.
//x:build !amd64 || purego

// X 0.0.2 — src/crypto/internal/fips140/edwards25519/field/fe_amd64_noasm.x
module field

import unsafe as _

//x:linkname fe_mul crypto/internal/fips140/edwards25519/field.feMul
function fe_mul(v: &Element, x: &Element, y: &Element) {
    fe_mul_generic(v, x, y)
}

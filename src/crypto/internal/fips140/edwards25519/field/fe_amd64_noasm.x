// Copyright (c) 2019 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.
//go:build !amd64 || purego

// Translated from go1.27.5 src/crypto/internal/fips140/edwards25519/field/fe_amd64_noasm.go
module field

import unsafe as _

//go:linkname fe_mul crypto/internal/fips140/edwards25519/field.feMul
function fe_mul(v: &Element, x: &Element, y: &Element) {
    fe_mul_generic(v, x, y)
}

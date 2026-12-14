// Copyright 2016 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// Translated from go1.27.5 src/math/export_s390x_test.go
module math

import unsafe as _

//go:linkname log10_no_vec math.Log10NoVec
// Export internal functions and variable for testing.
export let log10_no_vec = log10_inner

//go:linkname cos_no_vec math.CosNoVec
export let cos_no_vec = cos_inner_2

//go:linkname cosh_no_vec math.CoshNoVec
export let cosh_no_vec = cosh_inner

//go:linkname sin_no_vec math.SinNoVec
export let sin_no_vec = sin_inner_2

//go:linkname sinh_no_vec math.SinhNoVec
export let sinh_no_vec = sinh_inner

//go:linkname tanh_no_vec math.TanhNoVec
export let tanh_no_vec = tanh_inner

//go:linkname log1p_novec math.Log1pNovec
export let log1p_novec = log1p_inner

//go:linkname atanh_novec math.AtanhNovec
export let atanh_novec = atanh_inner

//go:linkname acos_novec math.AcosNovec
export let acos_novec = acos_inner

//go:linkname acosh_novec math.AcoshNovec
export let acosh_novec = acosh_inner

//go:linkname asin_novec math.AsinNovec
export let asin_novec = asin_inner

//go:linkname asinh_novec math.AsinhNovec
export let asinh_novec = asinh_inner

//go:linkname erf_novec math.ErfNovec
export let erf_novec = erf_inner

//go:linkname erfc_novec math.ErfcNovec
export let erfc_novec = erfc_inner

//go:linkname atan_novec math.AtanNovec
export let atan_novec = atan_inner

//go:linkname atan2_novec math.Atan2Novec
export let atan2_novec = atan2_inner

//go:linkname cbrt_novec math.CbrtNovec
export let cbrt_novec = cbrt_inner

//go:linkname log_novec math.LogNovec
export let log_novec = log_inner

//go:linkname tan_novec math.TanNovec
export let tan_novec = tan_inner

//go:linkname exp_novec math.ExpNovec
export let exp_novec = exp_inner

//go:linkname expm1_novec math.Expm1Novec
export let expm1_novec = expm1_inner

//go:linkname pow_novec math.PowNovec
export let pow_novec = pow_inner

//go:linkname hypot_novec math.HypotNovec
export let hypot_novec = hypot_inner

//go:linkname has_vx math.HasVX
export let has_vx = has_vx_inner

// Copyright 2016 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// X 0.0.2 — src/math/export_s390x_test.x
module math

import unsafe as _

//x:linkname log10_no_vec math.Log10NoVec
// Export internal functions and variable for testing.
export let log10_no_vec = log10_inner

//x:linkname cos_no_vec math.CosNoVec
export let cos_no_vec = cos_inner_2

//x:linkname cosh_no_vec math.CoshNoVec
export let cosh_no_vec = cosh_inner

//x:linkname sin_no_vec math.SinNoVec
export let sin_no_vec = sin_inner_2

//x:linkname sinh_no_vec math.SinhNoVec
export let sinh_no_vec = sinh_inner

//x:linkname tanh_no_vec math.TanhNoVec
export let tanh_no_vec = tanh_inner

//x:linkname log1p_novec math.Log1pNovec
export let log1p_novec = log1p_inner

//x:linkname atanh_novec math.AtanhNovec
export let atanh_novec = atanh_inner

//x:linkname acos_novec math.AcosNovec
export let acos_novec = acos_inner

//x:linkname acosh_novec math.AcoshNovec
export let acosh_novec = acosh_inner

//x:linkname asin_novec math.AsinNovec
export let asin_novec = asin_inner

//x:linkname asinh_novec math.AsinhNovec
export let asinh_novec = asinh_inner

//x:linkname erf_novec math.ErfNovec
export let erf_novec = erf_inner

//x:linkname erfc_novec math.ErfcNovec
export let erfc_novec = erfc_inner

//x:linkname atan_novec math.AtanNovec
export let atan_novec = atan_inner

//x:linkname atan2_novec math.Atan2Novec
export let atan2_novec = atan2_inner

//x:linkname cbrt_novec math.CbrtNovec
export let cbrt_novec = cbrt_inner

//x:linkname log_novec math.LogNovec
export let log_novec = log_inner

//x:linkname tan_novec math.TanNovec
export let tan_novec = tan_inner

//x:linkname exp_novec math.ExpNovec
export let exp_novec = exp_inner

//x:linkname expm1_novec math.Expm1Novec
export let expm1_novec = expm1_inner

//x:linkname pow_novec math.PowNovec
export let pow_novec = pow_inner

//x:linkname hypot_novec math.HypotNovec
export let hypot_novec = hypot_inner

//x:linkname has_vx math.HasVX
export let has_vx = has_vx_inner

// Copyright 2016 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// Translated from go1.27.5 src/math/export_s390x_test.go
module math

// Export internal functions and variable for testing.
export let log10_no_vec = log10_inner

export let cos_no_vec = cos_inner_2

export let cosh_no_vec = cosh_inner

export let sin_no_vec = sin_inner_2

export let sinh_no_vec = sinh_inner

export let tanh_no_vec = tanh_inner

export let log1p_novec = log1p_inner

export let atanh_novec = atanh_inner

export let acos_novec = acos_inner

export let acosh_novec = acosh_inner

export let asin_novec = asin_inner

export let asinh_novec = asinh_inner

export let erf_novec = erf_inner

export let erfc_novec = erfc_inner

export let atan_novec = atan_inner

export let atan2_novec = atan2_inner

export let cbrt_novec = cbrt_inner

export let log_novec = log_inner

export let tan_novec = tan_inner

export let exp_novec = exp_inner

export let expm1_novec = expm1_inner

export let pow_novec = pow_inner

export let hypot_novec = hypot_inner

export let has_vx = has_vx_inner

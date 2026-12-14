// Copyright 2016 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.
// Tests whether the non vector routines are working, even when the tests are run on a
// vector-capable machine.

// Translated from go1.27.5 src/math/arith_s390x_test.go
module math_test

import math as .
import testing

export function test_cos_novec(mutable t: &testing::T) {
    if not has_vx {
        t.common.skipf("no vector support")
    }
    {
        let mutable i = 0
        while i < vf.length() {
            {
                let f = cos_no_vec(vf[i])
                if not veryclose(cos[i], f) {
                    t.common.errorf("Cos(%g) = %g, want %g", vf[i], f, cos[i])
                }
            }
            i += 1
        }
    }
    {
        let mutable i = 0
        while i < vfcos_sc.length() {
            {
                let f = cos_no_vec(vfcos_sc[i])
                if not alike(cos_sc[i], f) {
                    t.common.errorf("Cos(%g) = %g, want %g", vfcos_sc[i], f, cos_sc[i])
                }
            }
            i += 1
        }
    }
}

export function test_cosh_novec(mutable t: &testing::T) {
    if not has_vx {
        t.common.skipf("no vector support")
    }
    {
        let mutable i = 0
        while i < vf.length() {
            {
                let f = cosh_no_vec(vf[i])
                if not close(cosh[i], f) {
                    t.common.errorf("Cosh(%g) = %g, want %g", vf[i], f, cosh[i])
                }
            }
            i += 1
        }
    }
    {
        let mutable i = 0
        while i < vfcosh_sc.length() {
            {
                let f = cosh_no_vec(vfcosh_sc[i])
                if not alike(cosh_sc[i], f) {
                    t.common.errorf("Cosh(%g) = %g, want %g", vfcosh_sc[i], f, cosh_sc[i])
                }
            }
            i += 1
        }
    }
}

export function test_sin_novec(mutable t: &testing::T) {
    if not has_vx {
        t.common.skipf("no vector support")
    }
    {
        let mutable i = 0
        while i < vf.length() {
            {
                let f = sin_no_vec(vf[i])
                if not veryclose(sin[i], f) {
                    t.common.errorf("Sin(%g) = %g, want %g", vf[i], f, sin[i])
                }
            }
            i += 1
        }
    }
    {
        let mutable i = 0
        while i < vfsin_sc.length() {
            {
                let f = sin_no_vec(vfsin_sc[i])
                if not alike(sin_sc[i], f) {
                    t.common.errorf("Sin(%g) = %g, want %g", vfsin_sc[i], f, sin_sc[i])
                }
            }
            i += 1
        }
    }
}

export function test_sinh_novec(mutable t: &testing::T) {
    if not has_vx {
        t.common.skipf("no vector support")
    }
    {
        let mutable i = 0
        while i < vf.length() {
            {
                let f = sinh_no_vec(vf[i])
                if not close(sinh[i], f) {
                    t.common.errorf("Sinh(%g) = %g, want %g", vf[i], f, sinh[i])
                }
            }
            i += 1
        }
    }
    {
        let mutable i = 0
        while i < vfsinh_sc.length() {
            {
                let f = sinh_no_vec(vfsinh_sc[i])
                if not alike(sinh_sc[i], f) {
                    t.common.errorf("Sinh(%g) = %g, want %g", vfsinh_sc[i], f, sinh_sc[i])
                }
            }
            i += 1
        }
    }
}

// Check that math functions of high angle values
// return accurate results. [Since (vf[i] + large) - large != vf[i],
// testing for Trig(vf[i] + large) == Trig(vf[i]), where large is
// a multiple of 2*Pi, is misleading.]
export function test_large_cos_novec(mutable t: &testing::T) {
    if not has_vx {
        t.common.skipf("no vector support")
    }
    let large = (100000 * PI) as float
    {
        let mutable i = 0
        while i < vf.length() {
            let f1 = cos_large[i]
            let f2 = cos_no_vec(vf[i] + large)
            if not close(f1, f2) {
                t.common.errorf("Cos(%g) = %g, want %g", vf[i] + large, f2, f1)
            }
            i += 1
        }
    }
}

export function test_large_sin_novec(mutable t: &testing::T) {
    if not has_vx {
        t.common.skipf("no vector support")
    }
    let large = (100000 * PI) as float
    {
        let mutable i = 0
        while i < vf.length() {
            let f1 = sin_large[i]
            let f2 = sin_no_vec(vf[i] + large)
            if not close(f1, f2) {
                t.common.errorf("Sin(%g) = %g, want %g", vf[i] + large, f2, f1)
            }
            i += 1
        }
    }
}

export function test_large_tan_novec(mutable t: &testing::T) {
    if not has_vx {
        t.common.skipf("no vector support")
    }
    let large = (100000 * PI) as float
    {
        let mutable i = 0
        while i < vf.length() {
            let f1 = tan_large[i]
            let f2 = tan_novec(vf[i] + large)
            if not close(f1, f2) {
                t.common.errorf("Tan(%g) = %g, want %g", vf[i] + large, f2, f1)
            }
            i += 1
        }
    }
}

export function test_tan_novec(mutable t: &testing::T) {
    if not has_vx {
        t.common.skipf("no vector support")
    }
    {
        let mutable i = 0
        while i < vf.length() {
            {
                let f = tan_novec(vf[i])
                if not veryclose(tan[i], f) {
                    t.common.errorf("Tan(%g) = %g, want %g", vf[i], f, tan[i])
                }
            }
            i += 1
        }
    }
    {
        let mutable i = 0
        while i < vfsin_sc.length() {
            {
                let f = tan_novec(vfsin_sc[i])
                if not alike(sin_sc[i], f) {
                    t.common.errorf("Tan(%g) = %g, want %g", vfsin_sc[i], f, sin_sc[i])
                }
            }
            i += 1
        }
    }
}

export function test_tanh_novec(mutable t: &testing::T) {
    if not has_vx {
        t.common.skipf("no vector support")
    }
    {
        let mutable i = 0
        while i < vf.length() {
            {
                let f = tanh_no_vec(vf[i])
                if not veryclose(tanh[i], f) {
                    t.common.errorf("Tanh(%g) = %g, want %g", vf[i], f, tanh[i])
                }
            }
            i += 1
        }
    }
    {
        let mutable i = 0
        while i < vftanh_sc.length() {
            {
                let f = tanh_no_vec(vftanh_sc[i])
                if not alike(tanh_sc[i], f) {
                    t.common.errorf("Tanh(%g) = %g, want %g", vftanh_sc[i], f, tanh_sc[i])
                }
            }
            i += 1
        }
    }
}

export function test_log10_novec(mutable t: &testing::T) {
    if not has_vx {
        t.common.skipf("no vector support")
    }
    {
        let mutable i = 0
        while i < vf.length() {
            let a = abs(vf[i])
            {
                let f = log10_no_vec(a)
                if not veryclose(log10[i], f) {
                    t.common.errorf("Log10(%g) = %g, want %g", a, f, log10[i])
                }
            }
            i += 1
        }
    }
    {
        let f = log10_no_vec(E)
        if f != LOG10_E {
            t.common.errorf("Log10(%g) = %g, want %g", E, f, LOG10_E)
        }
    }
    {
        let mutable i = 0
        while i < vflog_sc.length() {
            {
                let f = log10_no_vec(vflog_sc[i])
                if not alike(log_sc[i], f) {
                    t.common.errorf("Log10(%g) = %g, want %g", vflog_sc[i], f, log_sc[i])
                }
            }
            i += 1
        }
    }
}

export function test_log1p_novec(mutable t: &testing::T) {
    if not has_vx {
        t.common.skipf("no vector support")
    }
    {
        let mutable i = 0
        while i < vf.length() {
            let a = vf[i] / 100
            {
                let f = log1p_novec(a)
                if not veryclose(log1p[i], f) {
                    t.common.errorf("Log1p(%g) = %g, want %g", a, f, log1p[i])
                }
            }
            i += 1
        }
    }
    let a = 9.0
    {
        let f = log1p_novec(a)
        if f != LN10 {
            t.common.errorf("Log1p(%g) = %g, want %g", a, f, LN10)
        }
    }
    {
        let mutable i = 0
        while i < vflog_sc.length() {
            {
                let f = log1p_novec(vflog1p_sc[i])
                if not alike(log1p_sc[i], f) {
                    t.common.errorf("Log1p(%g) = %g, want %g", vflog1p_sc[i], f, log1p_sc[i])
                }
            }
            i += 1
        }
    }
}

export function test_atanh_novec(mutable t: &testing::T) {
    if not has_vx {
        t.common.skipf("no vector support")
    }
    {
        let mutable i = 0
        while i < vf.length() {
            let a = vf[i] / 10
            {
                let f = atanh_novec(a)
                if not veryclose(atanh[i], f) {
                    t.common.errorf("Atanh(%g) = %g, want %g", a, f, atanh[i])
                }
            }
            i += 1
        }
    }
    {
        let mutable i = 0
        while i < vfatanh_sc.length() {
            {
                let f = atanh_novec(vfatanh_sc[i])
                if not alike(atanh_sc[i], f) {
                    t.common.errorf("Atanh(%g) = %g, want %g", vfatanh_sc[i], f, atanh_sc[i])
                }
            }
            i += 1
        }
    }
}

export function test_acos_novec(mutable t: &testing::T) {
    if not has_vx {
        t.common.skipf("no vector support")
    }
    {
        let mutable i = 0
        while i < vf.length() {
            let a = vf[i] / 10
            {
                let f = acos_novec(a)
                if not close(acos[i], f) {
                    t.common.errorf("Acos(%g) = %g, want %g", a, f, acos[i])
                }
            }
            i += 1
        }
    }
    {
        let mutable i = 0
        while i < vfacos_sc.length() {
            {
                let f = acos_novec(vfacos_sc[i])
                if not alike(acos_sc[i], f) {
                    t.common.errorf("Acos(%g) = %g, want %g", vfacos_sc[i], f, acos_sc[i])
                }
            }
            i += 1
        }
    }
}

export function test_asin_novec(mutable t: &testing::T) {
    if not has_vx {
        t.common.skipf("no vector support")
    }
    {
        let mutable i = 0
        while i < vf.length() {
            let a = vf[i] / 10
            {
                let f = asin_novec(a)
                if not veryclose(asin[i], f) {
                    t.common.errorf("Asin(%g) = %g, want %g", a, f, asin[i])
                }
            }
            i += 1
        }
    }
    {
        let mutable i = 0
        while i < vfasin_sc.length() {
            {
                let f = asin_novec(vfasin_sc[i])
                if not alike(asin_sc[i], f) {
                    t.common.errorf("Asin(%g) = %g, want %g", vfasin_sc[i], f, asin_sc[i])
                }
            }
            i += 1
        }
    }
}

export function test_acosh_novec(mutable t: &testing::T) {
    if not has_vx {
        t.common.skipf("no vector support")
    }
    {
        let mutable i = 0
        while i < vf.length() {
            let a = 1 + abs(vf[i])
            {
                let f = acosh_novec(a)
                if not veryclose(acosh[i], f) {
                    t.common.errorf("Acosh(%g) = %g, want %g", a, f, acosh[i])
                }
            }
            i += 1
        }
    }
    {
        let mutable i = 0
        while i < vfacosh_sc.length() {
            {
                let f = acosh_novec(vfacosh_sc[i])
                if not alike(acosh_sc[i], f) {
                    t.common.errorf("Acosh(%g) = %g, want %g", vfacosh_sc[i], f, acosh_sc[i])
                }
            }
            i += 1
        }
    }
}

export function test_asinh_novec(mutable t: &testing::T) {
    if not has_vx {
        t.common.skipf("no vector support")
    }
    {
        let mutable i = 0
        while i < vf.length() {
            {
                let f = asinh_novec(vf[i])
                if not veryclose(asinh[i], f) {
                    t.common.errorf("Asinh(%g) = %g, want %g", vf[i], f, asinh[i])
                }
            }
            i += 1
        }
    }
    {
        let mutable i = 0
        while i < vfasinh_sc.length() {
            {
                let f = asinh_novec(vfasinh_sc[i])
                if not alike(asinh_sc[i], f) {
                    t.common.errorf("Asinh(%g) = %g, want %g", vfasinh_sc[i], f, asinh_sc[i])
                }
            }
            i += 1
        }
    }
}

export function test_erf_novec(mutable t: &testing::T) {
    if not has_vx {
        t.common.skipf("no vector support")
    }
    {
        let mutable i = 0
        while i < vf.length() {
            let a = vf[i] / 10
            {
                let f = erf_novec(a)
                if not veryclose(erf[i], f) {
                    t.common.errorf("Erf(%g) = %g, want %g", a, f, erf[i])
                }
            }
            i += 1
        }
    }
    {
        let mutable i = 0
        while i < vferf_sc.length() {
            {
                let f = erf_novec(vferf_sc[i])
                if not alike(erf_sc[i], f) {
                    t.common.errorf("Erf(%g) = %g, want %g", vferf_sc[i], f, erf_sc[i])
                }
            }
            i += 1
        }
    }
}

export function test_erfc_novec(mutable t: &testing::T) {
    if not has_vx {
        t.common.skipf("no vector support")
    }
    {
        let mutable i = 0
        while i < vf.length() {
            let a = vf[i] / 10
            {
                let f = erfc_novec(a)
                if not veryclose(erfc[i], f) {
                    t.common.errorf("Erfc(%g) = %g, want %g", a, f, erfc[i])
                }
            }
            i += 1
        }
    }
    {
        let mutable i = 0
        while i < vferfc_sc.length() {
            {
                let f = erfc_novec(vferfc_sc[i])
                if not alike(erfc_sc[i], f) {
                    t.common.errorf("Erfc(%g) = %g, want %g", vferfc_sc[i], f, erfc_sc[i])
                }
            }
            i += 1
        }
    }
}

export function test_atan_novec(mutable t: &testing::T) {
    if not has_vx {
        t.common.skipf("no vector support")
    }
    {
        let mutable i = 0
        while i < vf.length() {
            {
                let f = atan_novec(vf[i])
                if not veryclose(atan[i], f) {
                    t.common.errorf("Atan(%g) = %g, want %g", vf[i], f, atan[i])
                }
            }
            i += 1
        }
    }
    {
        let mutable i = 0
        while i < vfatan_sc.length() {
            {
                let f = atan_novec(vfatan_sc[i])
                if not alike(atan_sc[i], f) {
                    t.common.errorf("Atan(%g) = %g, want %g", vfatan_sc[i], f, atan_sc[i])
                }
            }
            i += 1
        }
    }
}

export function test_atan2_novec(mutable t: &testing::T) {
    if not has_vx {
        t.common.skipf("no vector support")
    }
    {
        let mutable i = 0
        while i < vf.length() {
            {
                let f = atan2_novec(10, vf[i])
                if not veryclose(atan2[i], f) {
                    t.common.errorf("Atan2(10, %g) = %g, want %g", vf[i], f, atan2[i])
                }
            }
            i += 1
        }
    }
    {
        let mutable i = 0
        while i < vfatan2_sc.length() {
            {
                let f = atan2_novec(vfatan2_sc[i][0], vfatan2_sc[i][1])
                if not alike(atan2_sc[i], f) {
                    t.common.errorf("Atan2(%g, %g) = %g, want %g", vfatan2_sc[i][0], vfatan2_sc[i][1], f, atan2_sc[i])
                }
            }
            i += 1
        }
    }
}

export function test_cbrt_novec(mutable t: &testing::T) {
    if not has_vx {
        t.common.skipf("no vector support")
    }
    {
        let mutable i = 0
        while i < vf.length() {
            {
                let f = cbrt_novec(vf[i])
                if not veryclose(cbrt[i], f) {
                    t.common.errorf("Cbrt(%g) = %g, want %g", vf[i], f, cbrt[i])
                }
            }
            i += 1
        }
    }
    {
        let mutable i = 0
        while i < vfcbrt_sc.length() {
            {
                let f = cbrt_novec(vfcbrt_sc[i])
                if not alike(cbrt_sc[i], f) {
                    t.common.errorf("Cbrt(%g) = %g, want %g", vfcbrt_sc[i], f, cbrt_sc[i])
                }
            }
            i += 1
        }
    }
}

export function test_log_novec(mutable t: &testing::T) {
    if not has_vx {
        t.common.skipf("no vector support")
    }
    {
        let mutable i = 0
        while i < vf.length() {
            let a = abs(vf[i])
            {
                let f = log_novec(a)
                if log[i] != f {
                    t.common.errorf("Log(%g) = %g, want %g", a, f, log[i])
                }
            }
            i += 1
        }
    }
    {
        let f = log_novec(10)
        if f != LN10 {
            t.common.errorf("Log(%g) = %g, want %g", 10.0, f, LN10)
        }
    }
    {
        let mutable i = 0
        while i < vflog_sc.length() {
            {
                let f = log_novec(vflog_sc[i])
                if not alike(log_sc[i], f) {
                    t.common.errorf("Log(%g) = %g, want %g", vflog_sc[i], f, log_sc[i])
                }
            }
            i += 1
        }
    }
}

export function test_exp_novec(mutable t: &testing::T) {
    if not has_vx {
        t.common.skipf("no vector support")
    }
    test_exp_novec_inner(t, exp, "Exp")
    test_exp_novec_inner(t, exp_go, "ExpGo")
}

function test_exp_novec_inner(mutable t: &testing::T, exp: (float) -> float, name: string) {
    {
        let mutable i = 0
        while i < vf.length() {
            {
                let f = exp_novec(vf[i])
                if not veryclose(exp[i], f) {
                    t.common.errorf("%s(%g) = %g, want %g", name, vf[i], f, exp[i])
                }
            }
            i += 1
        }
    }
    {
        let mutable i = 0
        while i < vfexp_sc.length() {
            {
                let f = exp_novec(vfexp_sc[i])
                if not alike(exp_sc[i], f) {
                    t.common.errorf("%s(%g) = %g, want %g", name, vfexp_sc[i], f, exp_sc[i])
                }
            }
            i += 1
        }
    }
}

export function test_expm1_novec(mutable t: &testing::T) {
    if not has_vx {
        t.common.skipf("no vector support")
    }
    {
        let mutable i = 0
        while i < vf.length() {
            let a = vf[i] / 100
            {
                let f = expm1_novec(a)
                if not veryclose(expm1[i], f) {
                    t.common.errorf("Expm1(%g) = %g, want %g", a, f, expm1[i])
                }
            }
            i += 1
        }
    }
    {
        let mutable i = 0
        while i < vf.length() {
            let a = vf[i] * 10
            {
                let f = expm1_novec(a)
                if not close(expm1_large[i], f) {
                    t.common.errorf("Expm1(%g) = %g, want %g", a, f, expm1_large[i])
                }
            }
            i += 1
        }
    }
    {
        let mutable i = 0
        while i < vfexpm1_sc.length() {
            {
                let f = expm1_novec(vfexpm1_sc[i])
                if not alike(expm1_sc[i], f) {
                    t.common.errorf("Expm1(%g) = %g, want %g", vfexpm1_sc[i], f, expm1_sc[i])
                }
            }
            i += 1
        }
    }
}

export function test_pow_novec(mutable t: &testing::T) {
    if not has_vx {
        t.common.skipf("no vector support")
    }
    {
        let mutable i = 0
        while i < vf.length() {
            {
                let f = pow_novec(10, vf[i])
                if not close(pow[i], f) {
                    t.common.errorf("Pow(10, %g) = %g, want %g", vf[i], f, pow[i])
                }
            }
            i += 1
        }
    }
    {
        let mutable i = 0
        while i < vfpow_sc.length() {
            {
                let f = pow_novec(vfpow_sc[i][0], vfpow_sc[i][1])
                if not alike(pow_sc[i], f) {
                    t.common.errorf("Pow(%g, %g) = %g, want %g", vfpow_sc[i][0], vfpow_sc[i][1], f, pow_sc[i])
                }
            }
            i += 1
        }
    }
}

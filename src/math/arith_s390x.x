// Copyright 2016 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// Translated from go1.27.5 src/math/arith_s390x.go
module math

import internal.cpu

extern function exp_trampoline_setup(x: float) -> float

extern function exp_asm(x: float) -> float

extern function log_trampoline_setup(x: float) -> float

extern function log_asm(x: float) -> float

const HAVE_ARCH_LOG10 = true

extern function arch_log10(x: float) -> float

extern function log10_trampoline_setup(x: float) -> float

extern function log10_asm(x: float) -> float

const HAVE_ARCH_COS = true

extern function arch_cos(x: float) -> float

extern function cos_trampoline_setup(x: float) -> float

extern function cos_asm(x: float) -> float

const HAVE_ARCH_COSH = true

extern function arch_cosh(x: float) -> float

extern function cosh_trampoline_setup(x: float) -> float

extern function cosh_asm(x: float) -> float

const HAVE_ARCH_SIN = true

extern function arch_sin(x: float) -> float

extern function sin_trampoline_setup(x: float) -> float

extern function sin_asm(x: float) -> float

const HAVE_ARCH_SINH = true

extern function arch_sinh(x: float) -> float

extern function sinh_trampoline_setup(x: float) -> float

extern function sinh_asm(x: float) -> float

const HAVE_ARCH_TANH = true

extern function arch_tanh(x: float) -> float

extern function tanh_trampoline_setup(x: float) -> float

extern function tanh_asm(x: float) -> float

const HAVE_ARCH_LOG1P = true

extern function arch_log1p(x: float) -> float

extern function log1p_trampoline_setup(x: float) -> float

extern function log1p_asm(x: float) -> float

const HAVE_ARCH_ATANH = true

extern function arch_atanh(x: float) -> float

extern function atanh_trampoline_setup(x: float) -> float

extern function atanh_asm(x: float) -> float

const HAVE_ARCH_ACOS = true

extern function arch_acos(x: float) -> float

extern function acos_trampoline_setup(x: float) -> float

extern function acos_asm(x: float) -> float

const HAVE_ARCH_ACOSH = true

extern function arch_acosh(x: float) -> float

extern function acosh_trampoline_setup(x: float) -> float

extern function acosh_asm(x: float) -> float

const HAVE_ARCH_ASIN = true

extern function arch_asin(x: float) -> float

extern function asin_trampoline_setup(x: float) -> float

extern function asin_asm(x: float) -> float

const HAVE_ARCH_ASINH = true

extern function arch_asinh(x: float) -> float

extern function asinh_trampoline_setup(x: float) -> float

extern function asinh_asm(x: float) -> float

const HAVE_ARCH_ERF = true

extern function arch_erf(x: float) -> float

extern function erf_trampoline_setup(x: float) -> float

extern function erf_asm(x: float) -> float

const HAVE_ARCH_ERFC = true

extern function arch_erfc(x: float) -> float

extern function erfc_trampoline_setup(x: float) -> float

extern function erfc_asm(x: float) -> float

const HAVE_ARCH_ATAN = true

extern function arch_atan(x: float) -> float

extern function atan_trampoline_setup(x: float) -> float

extern function atan_asm(x: float) -> float

const HAVE_ARCH_ATAN2 = true

extern function arch_atan2(y: float, x: float) -> float

extern function atan2_trampoline_setup(x: float, y: float) -> float

extern function atan2_asm(x: float, y: float) -> float

const HAVE_ARCH_CBRT = true

extern function arch_cbrt(x: float) -> float

extern function cbrt_trampoline_setup(x: float) -> float

extern function cbrt_asm(x: float) -> float

const HAVE_ARCH_TAN = true

extern function arch_tan(x: float) -> float

extern function tan_trampoline_setup(x: float) -> float

extern function tan_asm(x: float) -> float

const HAVE_ARCH_EXPM1 = true

extern function arch_expm1(x: float) -> float

extern function expm1_trampoline_setup(x: float) -> float

extern function expm1_asm(x: float) -> float

const HAVE_ARCH_POW = false

extern function arch_pow(x: float, y: float) -> float

extern function pow_trampoline_setup(x: float, y: float) -> float

extern function pow_asm(x: float, y: float) -> float

const HAVE_ARCH_FREXP = false

function arch_frexp(x: float) -> (float, integer) {
    panic("not implemented")
}

const HAVE_ARCH_LDEXP = false

function arch_ldexp(frac: float, exp: integer) -> float {
    panic("not implemented")
}

const HAVE_ARCH_LOG2 = false

function arch_log2(x: float) -> float {
    panic("not implemented")
}

const HAVE_ARCH_MOD = false

function arch_mod(x: float, y: float) -> float {
    panic("not implemented")
}

const HAVE_ARCH_REMAINDER = false

function arch_remainder(x: float, y: float) -> float {
    panic("not implemented")
}

// has_vx reports whether the machine has the z/Architecture
// vector facility installed and enabled.
let has_vx = cpu::s390_x.has_vx

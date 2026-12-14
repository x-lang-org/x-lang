// Copyright 2021 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.
//go:build !s390x
// This is a large group of functions that most architectures don't
// implement in assembly.

// Translated from go1.27.5 src/math/stubs.go
module math

const HAVE_ARCH_ACOS = false

function arch_acos(x: float) -> float {
    panic("not implemented")
}

const HAVE_ARCH_ACOSH = false

function arch_acosh(x: float) -> float {
    panic("not implemented")
}

const HAVE_ARCH_ASIN = false

function arch_asin(x: float) -> float {
    panic("not implemented")
}

const HAVE_ARCH_ASINH = false

function arch_asinh(x: float) -> float {
    panic("not implemented")
}

const HAVE_ARCH_ATAN = false

function arch_atan(x: float) -> float {
    panic("not implemented")
}

const HAVE_ARCH_ATAN2 = false

function arch_atan2(y: float, x: float) -> float {
    panic("not implemented")
}

const HAVE_ARCH_ATANH = false

function arch_atanh(x: float) -> float {
    panic("not implemented")
}

const HAVE_ARCH_CBRT = false

function arch_cbrt(x: float) -> float {
    panic("not implemented")
}

const HAVE_ARCH_COS = false

function arch_cos(x: float) -> float {
    panic("not implemented")
}

const HAVE_ARCH_COSH = false

function arch_cosh(x: float) -> float {
    panic("not implemented")
}

const HAVE_ARCH_ERF = false

function arch_erf(x: float) -> float {
    panic("not implemented")
}

const HAVE_ARCH_ERFC = false

function arch_erfc(x: float) -> float {
    panic("not implemented")
}

const HAVE_ARCH_EXPM1 = false

function arch_expm1(x: float) -> float {
    panic("not implemented")
}

const HAVE_ARCH_FREXP = false

function arch_frexp(x: float) -> (float, integer) {
    panic("not implemented")
}

const HAVE_ARCH_LDEXP = false

function arch_ldexp(frac: float, exp: integer) -> float {
    panic("not implemented")
}

const HAVE_ARCH_LOG10 = false

function arch_log10(x: float) -> float {
    panic("not implemented")
}

const HAVE_ARCH_LOG2 = false

function arch_log2(x: float) -> float {
    panic("not implemented")
}

const HAVE_ARCH_LOG1P = false

function arch_log1p(x: float) -> float {
    panic("not implemented")
}

const HAVE_ARCH_MOD = false

function arch_mod(x: float, y: float) -> float {
    panic("not implemented")
}

const HAVE_ARCH_POW = false

function arch_pow(x: float, y: float) -> float {
    panic("not implemented")
}

const HAVE_ARCH_REMAINDER = false

function arch_remainder(x: float, y: float) -> float {
    panic("not implemented")
}

const HAVE_ARCH_SIN = false

function arch_sin(x: float) -> float {
    panic("not implemented")
}

const HAVE_ARCH_SINH = false

function arch_sinh(x: float) -> float {
    panic("not implemented")
}

const HAVE_ARCH_TAN = false

function arch_tan(x: float) -> float {
    panic("not implemented")
}

const HAVE_ARCH_TANH = false

function arch_tanh(x: float) -> float {
    panic("not implemented")
}

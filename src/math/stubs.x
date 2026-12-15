// Copyright 2021 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.
//x:build !s390x
// This is a large group of functions that most architectures don't
// implement in assembly.

// X 0.0.2 — src/math/stubs.x
module math

import unsafe as _

const HAVE_ARCH_ACOS = false

//x:linkname arch_acos math.archAcos
function arch_acos(x: float) -> float {
    panic("not implemented")
}

const HAVE_ARCH_ACOSH = false

//x:linkname arch_acosh math.archAcosh
function arch_acosh(x: float) -> float {
    panic("not implemented")
}

const HAVE_ARCH_ASIN = false

//x:linkname arch_asin math.archAsin
function arch_asin(x: float) -> float {
    panic("not implemented")
}

const HAVE_ARCH_ASINH = false

//x:linkname arch_asinh math.archAsinh
function arch_asinh(x: float) -> float {
    panic("not implemented")
}

const HAVE_ARCH_ATAN = false

//x:linkname arch_atan math.archAtan
function arch_atan(x: float) -> float {
    panic("not implemented")
}

const HAVE_ARCH_ATAN2 = false

//x:linkname arch_atan2 math.archAtan2
function arch_atan2(y: float, x: float) -> float {
    panic("not implemented")
}

const HAVE_ARCH_ATANH = false

//x:linkname arch_atanh math.archAtanh
function arch_atanh(x: float) -> float {
    panic("not implemented")
}

const HAVE_ARCH_CBRT = false

//x:linkname arch_cbrt math.archCbrt
function arch_cbrt(x: float) -> float {
    panic("not implemented")
}

const HAVE_ARCH_COS = false

//x:linkname arch_cos math.archCos
function arch_cos(x: float) -> float {
    panic("not implemented")
}

const HAVE_ARCH_COSH = false

//x:linkname arch_cosh math.archCosh
function arch_cosh(x: float) -> float {
    panic("not implemented")
}

const HAVE_ARCH_ERF = false

//x:linkname arch_erf math.archErf
function arch_erf(x: float) -> float {
    panic("not implemented")
}

const HAVE_ARCH_ERFC = false

//x:linkname arch_erfc math.archErfc
function arch_erfc(x: float) -> float {
    panic("not implemented")
}

const HAVE_ARCH_EXPM1 = false

//x:linkname arch_expm1 math.archExpm1
function arch_expm1(x: float) -> float {
    panic("not implemented")
}

const HAVE_ARCH_FREXP = false

//x:linkname arch_frexp math.archFrexp
function arch_frexp(x: float) -> (float, integer) {
    panic("not implemented")
}

const HAVE_ARCH_LDEXP = false

//x:linkname arch_ldexp math.archLdexp
function arch_ldexp(frac: float, exp: integer) -> float {
    panic("not implemented")
}

const HAVE_ARCH_LOG10 = false

//x:linkname arch_log10 math.archLog10
function arch_log10(x: float) -> float {
    panic("not implemented")
}

const HAVE_ARCH_LOG2 = false

//x:linkname arch_log2 math.archLog2
function arch_log2(x: float) -> float {
    panic("not implemented")
}

const HAVE_ARCH_LOG1P = false

//x:linkname arch_log1p math.archLog1p
function arch_log1p(x: float) -> float {
    panic("not implemented")
}

const HAVE_ARCH_MOD = false

//x:linkname arch_mod math.archMod
function arch_mod(x: float, y: float) -> float {
    panic("not implemented")
}

const HAVE_ARCH_POW = false

//x:linkname arch_pow math.archPow
function arch_pow(x: float, y: float) -> float {
    panic("not implemented")
}

const HAVE_ARCH_REMAINDER = false

//x:linkname arch_remainder math.archRemainder
function arch_remainder(x: float, y: float) -> float {
    panic("not implemented")
}

const HAVE_ARCH_SIN = false

//x:linkname arch_sin math.archSin
function arch_sin(x: float) -> float {
    panic("not implemented")
}

const HAVE_ARCH_SINH = false

//x:linkname arch_sinh math.archSinh
function arch_sinh(x: float) -> float {
    panic("not implemented")
}

const HAVE_ARCH_TAN = false

//x:linkname arch_tan math.archTan
function arch_tan(x: float) -> float {
    panic("not implemented")
}

const HAVE_ARCH_TANH = false

//x:linkname arch_tanh math.archTanh
function arch_tanh(x: float) -> float {
    panic("not implemented")
}

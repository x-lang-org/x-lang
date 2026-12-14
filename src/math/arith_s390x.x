// Copyright 2016 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// Translated from go1.27.5 src/math/arith_s390x.go
module math

import internal.cpu
import unsafe as _

//go:linkname exp_trampoline_setup math.expTrampolineSetup
extern function exp_trampoline_setup(x: float) -> float

//go:linkname exp_asm math.expAsm
extern function exp_asm(x: float) -> float

//go:linkname log_trampoline_setup math.logTrampolineSetup
extern function log_trampoline_setup(x: float) -> float

//go:linkname log_asm math.logAsm
extern function log_asm(x: float) -> float

const HAVE_ARCH_LOG10 = true

//go:linkname arch_log10 math.archLog10
extern function arch_log10(x: float) -> float

//go:linkname log10_trampoline_setup math.log10TrampolineSetup
extern function log10_trampoline_setup(x: float) -> float

//go:linkname log10_asm math.log10Asm
extern function log10_asm(x: float) -> float

const HAVE_ARCH_COS = true

//go:linkname arch_cos math.archCos
extern function arch_cos(x: float) -> float

//go:linkname cos_trampoline_setup math.cosTrampolineSetup
extern function cos_trampoline_setup(x: float) -> float

//go:linkname cos_asm math.cosAsm
extern function cos_asm(x: float) -> float

const HAVE_ARCH_COSH = true

//go:linkname arch_cosh math.archCosh
extern function arch_cosh(x: float) -> float

//go:linkname cosh_trampoline_setup math.coshTrampolineSetup
extern function cosh_trampoline_setup(x: float) -> float

//go:linkname cosh_asm math.coshAsm
extern function cosh_asm(x: float) -> float

const HAVE_ARCH_SIN = true

//go:linkname arch_sin math.archSin
extern function arch_sin(x: float) -> float

//go:linkname sin_trampoline_setup math.sinTrampolineSetup
extern function sin_trampoline_setup(x: float) -> float

//go:linkname sin_asm math.sinAsm
extern function sin_asm(x: float) -> float

const HAVE_ARCH_SINH = true

//go:linkname arch_sinh math.archSinh
extern function arch_sinh(x: float) -> float

//go:linkname sinh_trampoline_setup math.sinhTrampolineSetup
extern function sinh_trampoline_setup(x: float) -> float

//go:linkname sinh_asm math.sinhAsm
extern function sinh_asm(x: float) -> float

const HAVE_ARCH_TANH = true

//go:linkname arch_tanh math.archTanh
extern function arch_tanh(x: float) -> float

//go:linkname tanh_trampoline_setup math.tanhTrampolineSetup
extern function tanh_trampoline_setup(x: float) -> float

//go:linkname tanh_asm math.tanhAsm
extern function tanh_asm(x: float) -> float

const HAVE_ARCH_LOG1P = true

//go:linkname arch_log1p math.archLog1p
extern function arch_log1p(x: float) -> float

//go:linkname log1p_trampoline_setup math.log1pTrampolineSetup
extern function log1p_trampoline_setup(x: float) -> float

//go:linkname log1p_asm math.log1pAsm
extern function log1p_asm(x: float) -> float

const HAVE_ARCH_ATANH = true

//go:linkname arch_atanh math.archAtanh
extern function arch_atanh(x: float) -> float

//go:linkname atanh_trampoline_setup math.atanhTrampolineSetup
extern function atanh_trampoline_setup(x: float) -> float

//go:linkname atanh_asm math.atanhAsm
extern function atanh_asm(x: float) -> float

const HAVE_ARCH_ACOS = true

//go:linkname arch_acos math.archAcos
extern function arch_acos(x: float) -> float

//go:linkname acos_trampoline_setup math.acosTrampolineSetup
extern function acos_trampoline_setup(x: float) -> float

//go:linkname acos_asm math.acosAsm
extern function acos_asm(x: float) -> float

const HAVE_ARCH_ACOSH = true

//go:linkname arch_acosh math.archAcosh
extern function arch_acosh(x: float) -> float

//go:linkname acosh_trampoline_setup math.acoshTrampolineSetup
extern function acosh_trampoline_setup(x: float) -> float

//go:linkname acosh_asm math.acoshAsm
extern function acosh_asm(x: float) -> float

const HAVE_ARCH_ASIN = true

//go:linkname arch_asin math.archAsin
extern function arch_asin(x: float) -> float

//go:linkname asin_trampoline_setup math.asinTrampolineSetup
extern function asin_trampoline_setup(x: float) -> float

//go:linkname asin_asm math.asinAsm
extern function asin_asm(x: float) -> float

const HAVE_ARCH_ASINH = true

//go:linkname arch_asinh math.archAsinh
extern function arch_asinh(x: float) -> float

//go:linkname asinh_trampoline_setup math.asinhTrampolineSetup
extern function asinh_trampoline_setup(x: float) -> float

//go:linkname asinh_asm math.asinhAsm
extern function asinh_asm(x: float) -> float

const HAVE_ARCH_ERF = true

//go:linkname arch_erf math.archErf
extern function arch_erf(x: float) -> float

//go:linkname erf_trampoline_setup math.erfTrampolineSetup
extern function erf_trampoline_setup(x: float) -> float

//go:linkname erf_asm math.erfAsm
extern function erf_asm(x: float) -> float

const HAVE_ARCH_ERFC = true

//go:linkname arch_erfc math.archErfc
extern function arch_erfc(x: float) -> float

//go:linkname erfc_trampoline_setup math.erfcTrampolineSetup
extern function erfc_trampoline_setup(x: float) -> float

//go:linkname erfc_asm math.erfcAsm
extern function erfc_asm(x: float) -> float

const HAVE_ARCH_ATAN = true

//go:linkname arch_atan math.archAtan
extern function arch_atan(x: float) -> float

//go:linkname atan_trampoline_setup math.atanTrampolineSetup
extern function atan_trampoline_setup(x: float) -> float

//go:linkname atan_asm math.atanAsm
extern function atan_asm(x: float) -> float

const HAVE_ARCH_ATAN2 = true

//go:linkname arch_atan2 math.archAtan2
extern function arch_atan2(y: float, x: float) -> float

//go:linkname atan2_trampoline_setup math.atan2TrampolineSetup
extern function atan2_trampoline_setup(x: float, y: float) -> float

//go:linkname atan2_asm math.atan2Asm
extern function atan2_asm(x: float, y: float) -> float

const HAVE_ARCH_CBRT = true

//go:linkname arch_cbrt math.archCbrt
extern function arch_cbrt(x: float) -> float

//go:linkname cbrt_trampoline_setup math.cbrtTrampolineSetup
extern function cbrt_trampoline_setup(x: float) -> float

//go:linkname cbrt_asm math.cbrtAsm
extern function cbrt_asm(x: float) -> float

const HAVE_ARCH_TAN = true

//go:linkname arch_tan math.archTan
extern function arch_tan(x: float) -> float

//go:linkname tan_trampoline_setup math.tanTrampolineSetup
extern function tan_trampoline_setup(x: float) -> float

//go:linkname tan_asm math.tanAsm
extern function tan_asm(x: float) -> float

const HAVE_ARCH_EXPM1 = true

//go:linkname arch_expm1 math.archExpm1
extern function arch_expm1(x: float) -> float

//go:linkname expm1_trampoline_setup math.expm1TrampolineSetup
extern function expm1_trampoline_setup(x: float) -> float

//go:linkname expm1_asm math.expm1Asm
extern function expm1_asm(x: float) -> float

const HAVE_ARCH_POW = false

//go:linkname arch_pow math.archPow
extern function arch_pow(x: float, y: float) -> float

//go:linkname pow_trampoline_setup math.powTrampolineSetup
extern function pow_trampoline_setup(x: float, y: float) -> float

//go:linkname pow_asm math.powAsm
extern function pow_asm(x: float, y: float) -> float

const HAVE_ARCH_FREXP = false

//go:linkname arch_frexp math.archFrexp
function arch_frexp(x: float) -> (float, integer) {
    panic("not implemented")
}

const HAVE_ARCH_LDEXP = false

//go:linkname arch_ldexp math.archLdexp
function arch_ldexp(frac: float, exp: integer) -> float {
    panic("not implemented")
}

const HAVE_ARCH_LOG2 = false

//go:linkname arch_log2 math.archLog2
function arch_log2(x: float) -> float {
    panic("not implemented")
}

const HAVE_ARCH_MOD = false

//go:linkname arch_mod math.archMod
function arch_mod(x: float, y: float) -> float {
    panic("not implemented")
}

const HAVE_ARCH_REMAINDER = false

//go:linkname arch_remainder math.archRemainder
function arch_remainder(x: float, y: float) -> float {
    panic("not implemented")
}

//go:linkname has_vx math.hasVX
// has_vx reports whether the machine has the z/Architecture
// vector facility installed and enabled.
let has_vx = cpu::s390_x.has_vx

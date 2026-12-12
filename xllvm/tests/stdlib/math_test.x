// math acceptance tests.
//
// Expected lines are Go's math package output for the same calls (Go's
// math_test.go tables).  Two comparison helpers:
//
//   g(x)   - strconv.FormatFloat(x, 'g', -1, 64): exact shortest round-trip.
//            Used for constants and the IEEE-754-exact operations (abs,
//            floor, ceil, trunc, round, copysign, frexp, modf, ldexp, bits).
//   g12(x) - 'g' with 12 significant digits.  Used for the transcendental
//            functions.  Go documents that package math does not guarantee
//            bit-identical results across architectures, and this host's C
//            library differs from glibc by up to 1 ulp on exp/sin (verified by
//            comparing 804 bit patterns); 12 digits is far tighter than any
//            such difference and still pins the value.

import std.math
import std.strconv

function g(x: float) -> string {
    return strconv.format_float(x, 103, -1, 64)
}

function g12(x: float) -> string {
    return strconv.format_float(x, 103, 11, 64)
}

function main() -> integer {
    // ---- constants ---------------------------------------------------------
    println(g(math.Pi))
    println(g(math.E))
    println(g(math.Phi))
    println(g(math.Sqrt2))
    println(g(math.Ln2))
    println(g(math.Log2E))
    println(g(math.MaxFloat64))
    println(g(math.SmallestNonzeroFloat64))
    println(math.MaxInt)
    println(math.MinInt)
    println(math.MaxUint32)

    // ---- bit access --------------------------------------------------------
    println(math.float64bits(1.0) == 0x3FF0000000000000)
    println(math.float64frombits(0x3FF0000000000000) == 1.0)
    println(math.float64bits(-0.0) < 0)
    println(math.float64bits(math.nan()) == 0x7FF8000000000001)

    // ---- special values ----------------------------------------------------
    println(math.is_nan(math.nan()))
    println(math.is_nan(1.0))
    println(math.is_inf(math.inf(1), 0))
    println(math.is_inf(math.inf(1), 1))
    println(math.is_inf(math.inf(1), -1))
    println(math.is_inf(math.inf(-1), -1))
    println(g(math.inf(1)))
    println(g(math.inf(-1)))
    println(math.signbit(-0.0))
    println(math.signbit(0.0))

    // ---- basic -------------------------------------------------------------
    println(g(math.abs(-3.5)))
    println(g(math.ceil(2.1)))
    println(g(math.ceil(-2.1)))
    println(g(math.floor(2.9)))
    println(g(math.floor(-2.1)))
    println(g(math.trunc(2.9)))
    println(g(math.trunc(-2.9)))
    println(g(math.round(2.5)))
    println(g(math.round(-2.5)))
    println(g(math.round_to_even(2.5)))
    println(g(math.round_to_even(3.5)))
    println(g(math.round_to_even(2.4)))
    println(g(math.max(3.0, 5.0)))
    println(g(math.min(3.0, 5.0)))
    println(math.is_nan(math.max(math.nan(), 1.0)))
    println(math.signbit(math.max(-0.0, 0.0)))
    println(g(math.dim(5.0, 3.0)))
    println(g(math.dim(3.0, 5.0)))
    println(g(math.copysign(3.0, -1.0)))

    // ---- powers and roots --------------------------------------------------
    println(g12(math.sqrt(2.0)))
    println(g12(math.sqrt(0.0)))
    println(math.is_nan(math.sqrt(-1.0)))
    println(g12(math.cbrt(27.0)))
    println(g12(math.pow(2.0, 10.0)))
    println(g12(math.pow(2.0, 0.5)))
    println(g12(math.pow10(3)))
    println(g12(math.pow10(-2)))

    // ---- exp / log ---------------------------------------------------------
    println(g12(math.exp(0.0)))
    println(g12(math.exp(1.0)))
    println(g12(math.exp2(10.0)))
    println(g12(math.expm1(0.0)))
    println(g12(math.log(1.0)))
    println(g12(math.log(math.E)))
    println(g12(math.log10(1000.0)))
    println(g12(math.log2(1024.0)))
    println(g12(math.log1p(0.0)))

    // ---- trig --------------------------------------------------------------
    println(g12(math.sin(0.0)))
    println(g12(math.cos(0.0)))
    println(g12(math.sin(math.Pi / 2.0)))
    println(g12(math.tan(0.0)))
    println(g12(math.asin(1.0)))
    println(g12(math.acos(1.0)))
    println(g12(math.atan(1.0)))
    println(g12(math.atan2(1.0, 1.0)))
    println(g12(math.sinh(0.0)))
    println(g12(math.cosh(0.0)))
    println(g12(math.tanh(0.0)))
    println(g12(math.atanh(0.0)))
    println(g12(math.hypot(3.0, 4.0)))

    // ---- mod / remainder ---------------------------------------------------
    println(g12(math.mod(5.5, 2.0)))
    println(g12(math.mod(-5.5, 2.0)))
    println(g12(math.remainder(5.5, 2.0)))
    println(g12(math.nextafter(1.0, 2.0)))
    println(g12(math.logb(8.0)))
    println(math.ilogb(8))
    println(g12(math.fma(2.0, 3.0, 4.0)))

    // ---- decomposition -----------------------------------------------------
    let fr = math.frexp(8.0)
    println(g(fr.frac))
    println(fr.exp)
    let fr2 = math.frexp(0.0)
    println(g(fr2.frac))
    println(fr2.exp)
    println(g(math.ldexp(0.5, 4)))
    let mf = math.modf(3.75)
    println(g(mf.int_part))
    println(g(mf.frac))
    let mf2 = math.modf(-3.75)
    println(g(mf2.int_part))
    println(g(mf2.frac))

    // ---- special functions -------------------------------------------------
    println(g12(math.erf(0.0)))
    println(g12(math.erfc(0.0)))
    println(g12(math.gamma(5.0)))
    println(g12(math.lgamma(1.0)))

    0
}

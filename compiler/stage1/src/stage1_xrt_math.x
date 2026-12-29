// X stage1 runtime-core pure-X math helpers (module stage1_xrt_math)
//
// STATUS: WIRED (Round 3, pure-X runtime assembly).  This module is a standalone pure-X companion to
// `compiler/stage1/src/stage1_xrt.x` for a future X-implemented runtime's
// `_runtime_math_*` surface.  Wired into the pure-X runtime assembly (`stage1_xrt_runtime.x`) and consumed by the Round 3 pure-X XIR interpreter (`stage1_interp.x` / `stage1_xrt_gc_facade.x`); it is only exercised by
// `compiler/stage1/tests/xrt_math_smoke.x`.
//
// Dependency choice (honest):
//   - The module imports only the core stdlib `errors` module for the
//     `Result` choice type.  It does NOT import `math`, `floattext`, `bigint`,
//     `bits`, `bytes`, or any third-party module, and makes no `_runtime_*`
//     calls.  It never calls the C `sqrt`/libm builtins or the runtime's
//     `_runtime_math_*` primitives.
//   - All arithmetic is self-contained pure X: IEEE binary64 operations for
//     arithmetic/rounding and exact integer/bit manipulation for bit-pattern
//     conversion, scaling, remainder, and correctly rounded square root.
//     Float <-> bit-pattern conversion is implemented with arithmetic only
//     (chunked scaling by exact powers of two) rather than a host bitcast.
//
// Host model:
//   - Binary64, default IEEE round-to-nearest-even for arithmetic.  Pure X
//     cannot read or change the floating-point environment; `nearbyint`,
//     `rint`, `lrint`, `llrint`, and `roundeven` therefore implement the
//     default round-to-nearest-even mode.  The C runtime counterparts honor
//     the current fenv rounding mode if callers change it via
//     `_runtime_fenv_setround`.  `round_mode` implements the explicit mode
//     mapping of the runtime helper `x_round_with_mode` (0/5/default nearest
//     even, 1 floor, 2 ceil, 3 trunc, 4 half away from zero).
//   - X canonicalizes every NaN created as a float value to the positive
//     quiet NaN 0x7FF8000000000000 (`XV_CANONICAL_NAN` in the C runtime), so
//     NaN sign, payload, and signaling/quiet state are not observable in X
//     float values.  `math_to_bits` reports the canonical NaN bits for any
//     NaN value, `math_signbit` is false for NaN, `math_is_signaling` is
//     always false, and `totalorder` orders the canonical NaN after +Inf.
//     Raw integer bit patterns are still classified exactly by
//     `math_is_nan_bits`, `math_is_infinite_bits`, `math_is_signaling_bits`,
//     `math_is_quiet_nan_bits`, and `math_signbit_bits`; `math_from_bits`
//     materializes any NaN bit pattern as an X NaN (canonicalized on
//     observation/boxing).
//   - `fpclassify` returns the integer values produced by the current
//     runtime's C headers on Windows/mingw-w64: FP_NAN=256, FP_INFINITE=1280,
//     FP_ZERO=16384, FP_SUBNORMAL=17408, FP_NORMAL=1024 (also hard-coded by
//     stdlib `math.fpclassify`).  These macro values differ on glibc/musl
//     (0..4); the named constants below make the choice explicit.
//
// Public API (qualified as stage1_xrt_math.<name>; definitions carry the
// `stage1_xrt_math_` prefix):
//
//   Classification and bit patterns:
//     math_is_nan(value) -> boolean
//     math_is_infinite(value) -> boolean
//     math_is_finite(value) -> boolean
//     math_is_normal(value) -> boolean
//     math_is_subnormal(value) -> boolean
//     math_is_signaling(value) -> boolean          // always false for X NaNs
//     math_signbit(value) -> boolean
//     math_fpclassify(value) -> integer            // FP_* constants above
//     math_inf(sign) -> float                      // sign >= 0 -> +Inf
//     math_nan() -> float
//     math_canonicalize(value) -> float
//     math_to_bits(value) -> integer               // signed 64-bit bit pattern
//     math_from_bits(bits) -> float
//     math_is_nan_bits(bits) -> boolean            // raw bit pattern
//     math_is_infinite_bits(bits) -> boolean
//     math_is_signaling_bits(bits) -> boolean      // raw signaling NaN test
//     math_is_quiet_nan_bits(bits) -> boolean
//     math_signbit_bits(bits) -> boolean
//
//   Sign, ordering, scaling, and decomposition:
//     math_copysign(a, b) -> float
//     math_totalorder(a, b) -> integer             // -1 / 0 / 1
//     math_totalordermag(a, b) -> integer
//     math_nextafter(a, b) -> float
//     math_nexttoward(a, b) -> float               // runtime aliases nextafter
//     math_nextup(value) -> float
//     math_nextdown(value) -> float
//     math_ldexp(value, exponent) -> float         // exact, full int64 exponent
//     math_ldexp_checked(value, exponent) -> Result<float, Stage1XrtMathError>
//     math_ilogb(value) -> integer                 // INT_MIN for 0, INT_MAX NaN/Inf
//     math_llogb(value) -> integer
//     math_logb(value) -> float
//     math_frexp_frac(value) -> float              // NaN/Inf -> same, exp -1
//     math_frexp_exp(value) -> integer             // NaN/Inf -> -1, zero -> 0
//     math_modf_int(value) -> float
//     math_modf_frac(value) -> float
//
//   Rounding and integer rounding:
//     math_trunc(value) -> float
//     math_floor(value) -> float
//     math_ceil(value) -> float
//     math_round(value) -> float                   // half away from zero
//     math_nearbyint(value) -> float               // ties to even (default mode)
//     math_rint(value) -> float                    // ties to even (default mode)
//     math_roundeven(value) -> float               // ties to even
//     math_round_mode(value, mode) -> float        // runtime mode mapping
//     math_lrint(value) -> integer
//     math_llrint(value) -> integer
//     math_lround(value) -> integer
//     math_llround(value) -> integer
//     math_lrint_checked(value) -> Result<integer, Stage1XrtMathError>
//     math_llrint_checked(value) -> Result<integer, Stage1XrtMathError>
//     math_lround_checked(value) -> Result<integer, Stage1XrtMathError>
//     math_llround_checked(value) -> Result<integer, Stage1XrtMathError>
//
//   Basic arithmetic and remaining:
//     math_add(a, b) -> float
//     math_sub(a, b) -> float
//     math_mul(a, b) -> float
//     math_div(a, b) -> float
//     math_fdim(a, b) -> float
//     math_maximum(a, b) -> float                  // NaN-propagating fmax
//     math_minimum(a, b) -> float                  // NaN-propagating fmin
//     math_maximum_mag(a, b) -> float
//     math_minimum_mag(a, b) -> float
//     math_fmod(a, b) -> float
//     math_remainder(a, b) -> float
//     math_remquo_rem(a, b) -> float
//     math_remquo_quo(a, b) -> integer             // low 31 bits, sign of a/b
//     math_sqrt(value) -> float                    // correctly rounded binary64
//     math_rsqrt(value) -> float                   // 1 / sqrt(value)
//
//   Transcendental functions (wave 8, pure X, no libm):
//     math_exp(x) -> float                         // e^x
//     math_log(x) -> float                         // natural logarithm
//     math_log10(x) -> float                       // base-10 logarithm
//     math_pow(x, y) -> float                      // x^y (C99/IEEE special cases)
//     math_sin(x) -> float
//     math_cos(x) -> float
//     math_tan(x) -> float
//     math_asin(x) -> float
//     math_acos(x) -> float
//     math_atan(x) -> float
//     math_atan2(y, x) -> float
//     math_hypot(x, y) -> float
//     math_cbrt(x) -> float
//     math_fma(x, y, z) -> float                   // correctly rounded fused multiply-add
//
//   Error type:
//     choice Stage1XrtMathErrorKind {
//       domain,            // NaN/Inf where a finite integer is required
//       overflow,          // finite result overflows binary64 or int64
//       underflow,         // finite nonzero result underflows to zero
//       invalid_argument,  // exponent outside the C int range, etc.
//     }
//     record Stage1XrtMathError {
//       kind: Stage1XrtMathErrorKind,
//       message: string,   // deterministic, prefixed "stage1_xrt_math: "
//     }
//
// Exactness notes:
//   - `sqrt` computes floor(sqrt(M * 2^52)) with a binary longhand square
//     root (53 two-bit steps) and rounds using the exact remainder, so the
//     result is the correctly rounded binary64 square root for every input
//     (including subnormals and max finite); no libm is called.
//   - `fmod`, `remainder`, `remquo_rem`, and `remquo_quo` reduce the exact
//     normalized 53-bit significands with binary long division, so results
//     are exact and preserve the sign of the dividend for signed zero.
//     `remquo_quo` returns the nearest quotient modulo 2^31 with the sign of
//     a/b, matching the C runtime's musl/Windows behavior; the remainder
//     returned by `remquo_rem` is identical to `remainder`.
//   - `ldexp` scales through the exact significand/exponent representation:
//     normal results are exact, subnormal results use round-to-nearest-even
//     with guard/half/sticky comparison, overflow yields signed Inf, and
//     underflow yields signed zero.  It accepts the full signed 64-bit
//     exponent; the C runtime casts its exponent to 32-bit `int`, so results
//     agree for |exponent| <= 2147483647 and differ for larger magnitudes
//     (where the C cast is implementation-defined).  `ldexp_checked`
//     validates the C int range and reports overflow/underflow errors.
//   - `lrint`/`llrint`/`lround`/`llround` are exact for every finite value
//     whose rounded result fits signed 64-bit.  For NaN, Inf, and values
//     outside [-2^63, 2^63-1] the C cast is undefined/implementation-defined;
//     the total functions reproduce the behavior observed from the current
//     Windows UCRT runtime on this host (exact +/-2^63 wraps to INT64_MIN,
//     NaN/Inf and larger magnitudes return 0), while the `_checked` variants
//     return deterministic Result errors for domain/overflow instead.
//   - `nextafter`/`nexttoward`/`nextup`/`nextdown` step raw bit patterns and
//     match the runtime for all finite values, infinities, signed zeros, and
//     NaN (NaN inputs return canonical NaN; equal operands return the second
//     operand, preserving signed-zero ties).
//   - `maximum`/`minimum` propagate NaN and return the first operand when
//     the operands compare equal (including +0.0 vs -0.0), matching the
//     runtime's fmax/fmin wrapper; the magnitude variants use |a| vs |b|
//     and fall back to maximum/minimum on equal magnitudes.
//   - `round_mode` accepts the runtime helper's mode integers; any mode other
//     than 1..4 selects nearest-even (matching x_round_with_mode's switch).
//
// Wave 8 transcendental accuracy and method notes (pure X, binary64 only):
//   - exp: Cody-Waite reduction x = k*ln2 + r with ln2 split into LN2_HI
//     (20 trailing zero bits, so k*LN2_HI is exact for |k| <= 2^20) and
//     LN2_LO, |r| <= ln2/2, a degree-15 Taylor polynomial in Horner form,
//     and exact ldexp scaling.  Thresholds match the host C runtime:
//     exp(x) overflows to +Inf for x > 709.782712893384 and underflows to
//     +0 for x < -745.1332191019411.  Measured max error 1 ulp.
//   - log/log10: x = m*2^e with m in [sqrt(1/2), sqrt(2)); t = (m-1)/(m+1)
//     is computed in double-double (the denominator m+1 is split with
//     two_sum so its rounding error does not leak into t), the atanh series
//     through t^25 is evaluated in double-double arithmetic, and e*ln2 is
//     added using the LN2_HI/LN2_LO split.  log10 multiplies the
//     double-double log by a double-double split of 1/ln(10) and rounds
//     once.  Measured max error 1 ulp (log10(10), log10(100), ... round to
//     exact integers).
//   - pow: full C99/IEEE special-value table (signed zeros, infinities,
//     NaN rules, integer/odd-integer exponents for negative bases).  The
//     general case computes y*log(|x|) from the double-double log with
//     two_prod and evaluates exp from the reduction above using both the
//     high and low parts of the exponent argument, so relative error stays
//     small even when |y*log|x|| is large.  Measured max error 1 ulp on
//     host vectors including near overflow/underflow boundaries.
//   - sin/cos/tan: Payne-Hanek style range reduction against a 1280-bit
//     table of 2/pi.  For x = M*2^E with 53-bit M, a 216-bit fixed-point
//     window of 2/pi (8 limbs of 27 bits) is multiplied by M modulo 2^216
//     to obtain floor(x*2/pi) mod 4 and a 214-bit fraction; the fraction is
//     rounded to binary64 and multiplied by pi/2.  This stays accurate for
//     every finite binary64 input including |x| near DBL_MAX (remainder
//     error ~1-2 ulp).  The sin/cos kernels use degree-17/degree-20 Taylor
//     polynomials on |r| <= pi/4; tan uses sin(r)/cos(r) or -cos(r)/sin(r)
//     from the reduced r.  Measured max error: sin 2 ulp, cos 2 ulp, tan
//     4 ulp.
//   - atan/asin/acos/atan2: atan reduces |x| to |t| <= tan(pi/8) using
//     atan(x) = pi/4 + atan((x-1)/(x+1)) and atan(x) = pi/2 - atan(1/x),
//     then evaluates a Taylor series through t^53; asin uses
//     atan(x/sqrt(1-x^2)) for |x| <= 0.5 and pi/2 - 2*asin(sqrt((1-x)/2))
//     for |x| > 0.5; acos uses complementary half-angle forms; atan2 builds
//     on atan with explicit C99 quadrant/signed-zero/infinity rules.
//     Measured max error: atan 1 ulp, asin 3 ulp, acos 3 ulp, atan2 2 ulp.
//   - hypot: scales by max(|x|,|y|) and computes max*sqrt(1+(min/max)^2);
//     +/-Inf wins over NaN per C99/IEEE.  Measured max error 1 ulp.
//   - cbrt: normalizes |x| = m*2^E with m in [1,2), adjusts the exponent
//     to a multiple of 3 (c in [1,8)), runs 8 Newton iterations
//     y = (2y + c/y^2)/3, and scales with exact ldexp.  Measured max error
//     2 ulp.
//   - fma: correctly rounded.  Special values follow C99/IEEE (0*Inf -> NaN,
//     Inf plus opposite Inf -> NaN, signed-zero sums).  The general case
//     forms the exact 106-bit product in 16-bit limbs, aligns product and
//     addend as exact 3584-bit unsigned integers (112 32-bit limbs, covering
//     the full binary64 exponent range), adds/subtracts exactly, and rounds
//     once to binary64 with round-to-nearest-even (including subnormal
//     results and overflow to Inf).  Validated against the host
//     correctly-rounded fma on >150k vectors (random, cancellation,
//     subnormal, overflow boundary, exact-tie products) with 0 mismatches.
//   - All wave 8 functions are deterministic pure X, use only binary64
//     arithmetic and integer bit manipulation (no _runtime_* calls, no
//     libm), preserve X's canonical-NaN behavior, and ignore fenv rounding
//     modes (default round-to-nearest-even).  The accuracy numbers above
//     were measured against the host libm on stress vectors; they are not
//     formally proven bounds and may differ by an ulp from other libms.
//
// Explicitly omitted primitives (not faked or approximated):
//   - Transcendental/libm functions not implemented in wave 8: exp2,
//     exp10, expm1, exp2m1, exp10m1, log2, log1p, log2p1, log10p1, logp1,
//     sinh, cosh, tanh, asinh, acosh, atanh, sinpi, cospi, tanpi, asinpi,
//     acospi, atanpi, atan2pi, erf, erfc, tgamma, lgamma, powr, pown,
//     rootn, compoundn.
//   - quantize, quantum, samequantum, llquantexp: the runtime implements
//     these with libm log10/pow; exact decimal-quantum semantics would need
//     a big-integer decimal exponent/power implementation and are omitted.
//   - is_signaling on a float value is always false because X cannot hold a
//     signaling NaN; the bit-pattern predicate `math_is_signaling_bits`
//     implements the exact bit test for raw integer patterns.
//   - `_runtime_math_wrapping_add/sub/mul/negate` are 64-bit integer
//     wrapping helpers (not IEEE-754 math) and are outside this module's
//     scope.
//
// Honest limitations:
//   - Wired into the pure-X runtime assembly (Round 3); not yet wired into the C runtime, compiler, or stdlib.
//   - Bit-pattern conversion and remainder/sqrt use loops over 53..2150 bits
//     and list/float arithmetic; fine for a prototype and smoke tests, not
//     tuned for throughput.
//   - Wave 8 performance is prototype-grade: each trig reduction reads a
//     216-bit window from the 2/pi table bit by bit, log/pow use
//     double-double arithmetic, and fma performs 112-limb integer
//     add/subtract/round loops.  Correctness was prioritized over speed.
//   - Wave 8 accuracy is empirical (measured on host stress vectors), not
//     formally proven; near exp overflow/underflow thresholds and pow
//     boundary cases a 1 ulp difference from a given libm is possible.
//   - `rint`/`nearbyint`/`lrint`/`llrint` ignore any non-default fenv
//     rounding mode set through runtime helpers (pure X has no fenv access);
//     all wave 8 functions assume round-to-nearest-even.
//   - `fpclassify` constants match the current Windows runtime; other
//     platforms' C headers use different integers (stdlib math.fpclassify
//     makes the same Windows-specific choice).
//   - Total `lrint`/`llrint`/`lround`/`llround` out-of-range behavior is
//     host-runtime-specific; portable callers should use the `_checked`
//     variants.
//   - Single-threaded; no shared-state mutation between calls.

module stage1_xrt_math

import errors

// ---------------------------------------------------------------- constants

// Signed 64-bit bit-pattern helpers (X integer is signed 64-bit).
constant STAGE1_XRT_MATH_INT64_MIN = -9223372036854775807 - 1
constant STAGE1_XRT_MATH_SIGN_BIT = -9223372036854775807 - 1
constant STAGE1_XRT_MATH_ABS_MASK = 9223372036854775807
constant STAGE1_XRT_MATH_FRAC_MASK = 4503599627370495
constant STAGE1_XRT_MATH_TWO_POW_52 = 4503599627370496
constant STAGE1_XRT_MATH_TWO_POW_53 = 9007199254740992
constant STAGE1_XRT_MATH_CANONICAL_NAN_BITS = 9221120237041090560
constant STAGE1_XRT_MATH_POS_INF_BITS = 9218868437227405312
constant STAGE1_XRT_MATH_NEG_INF_BITS = -4503599627370496

constant STAGE1_XRT_MATH_INT32_MIN = -2147483648
constant STAGE1_XRT_MATH_INT32_MAX = 2147483647

// Exact binary64 powers of two used by the arithmetic bit conversions.
constant STAGE1_XRT_MATH_TWO_POW_512 = 1.3407807929942597e154
constant STAGE1_XRT_MATH_TWO_POW_256 = 1.157920892373162e77
constant STAGE1_XRT_MATH_TWO_POW_128 = 3.402823669209385e38
constant STAGE1_XRT_MATH_TWO_POW_64 = 1.8446744073709552e19
constant STAGE1_XRT_MATH_TWO_POW_32 = 4294967296.0
constant STAGE1_XRT_MATH_TWO_POW_16 = 65536.0
constant STAGE1_XRT_MATH_TWO_POW_8 = 256.0
constant STAGE1_XRT_MATH_TWO_POW_4 = 16.0
constant STAGE1_XRT_MATH_TWO_POW_2 = 4.0
constant STAGE1_XRT_MATH_TWO_POW_1 = 2.0

constant STAGE1_XRT_MATH_TWO_POW_M512 = 7.458340731200207e-155
constant STAGE1_XRT_MATH_TWO_POW_M256 = 8.636168555094445e-78
constant STAGE1_XRT_MATH_TWO_POW_M128 = 2.938735877055719e-39
constant STAGE1_XRT_MATH_TWO_POW_M64 = 5.421010862427522e-20
constant STAGE1_XRT_MATH_TWO_POW_M32 = 2.3283064365386963e-10
constant STAGE1_XRT_MATH_TWO_POW_M16 = 1.52587890625e-5
constant STAGE1_XRT_MATH_TWO_POW_M8 = 0.00390625
constant STAGE1_XRT_MATH_TWO_POW_M4 = 0.0625
constant STAGE1_XRT_MATH_TWO_POW_M2 = 0.25
constant STAGE1_XRT_MATH_TWO_POW_M1 = 0.5

constant STAGE1_XRT_MATH_TWO_POW_63 = 9223372036854775808.0
constant STAGE1_XRT_MATH_TWO_POW_52_FLOAT = 4503599627370496.0
constant STAGE1_XRT_MATH_TWO_POW_53_FLOAT = 9007199254740992.0

// fpclassify values produced by the current Windows/mingw-w64 runtime headers.
constant STAGE1_XRT_MATH_FP_NAN = 256
constant STAGE1_XRT_MATH_FP_INFINITE = 1280
constant STAGE1_XRT_MATH_FP_ZERO = 16384
constant STAGE1_XRT_MATH_FP_SUBNORMAL = 17408
constant STAGE1_XRT_MATH_FP_NORMAL = 1024

// ---------------------------------------------------------------- types

choice Stage1XrtMathErrorKind {
    domain,
    overflow,
    underflow,
    invalid_argument,
}

record Stage1XrtMathError {
    kind: Stage1XrtMathErrorKind,
    message: string,
}

// ---------------------------------------------------------------- error helpers

function stage1_xrt_math_internal_error(kind: Stage1XrtMathErrorKind, text: string) -> Stage1XrtMathError {
    return Stage1XrtMathError(kind: kind, message: "stage1_xrt_math: " + text)
}

// ---------------------------------------------------------------- internal value helpers

function stage1_xrt_math_internal_nan() -> float {
    let zero = 0.0
    return zero / zero
}

function stage1_xrt_math_internal_signed_zero(negative: boolean) -> float {
    let zero = 0.0
    if negative then {
        return -zero
    }
    return zero
}

function stage1_xrt_math_internal_inf(negative: boolean) -> float {
    let inf = 1.0 / 0.0
    if negative then {
        return -inf
    }
    return inf
}

// NaN results are canonicalized on observation; returning any NaN here is
// equivalent to the runtime's canonical quiet NaN after boxing.
function stage1_xrt_math_internal_canonicalize(value: float) -> float {
    if value != value then {
        return stage1_xrt_math_internal_nan()
    }
    return value
}

function stage1_xrt_math_internal_abs(value: float) -> float {
    if value < 0.0 then {
        return -value
    }
    return value
}

// Scale by 2^exponent using exact powers of two in bounded chunks.  For the
// callers in this module the intermediate and final results are normal (or
// exact subnormal products), so every multiplication is exact.
function stage1_xrt_math_internal_scale_pow2(value: float, exponent: integer) -> float {
    let mutable result = value
    let mutable e = exponent
    while e > 0 {
        if e >= 512 then {
            result = result * STAGE1_XRT_MATH_TWO_POW_512
            e -= 512
        } else if e >= 256 then {
            result = result * STAGE1_XRT_MATH_TWO_POW_256
            e -= 256
        } else if e >= 128 then {
            result = result * STAGE1_XRT_MATH_TWO_POW_128
            e -= 128
        } else if e >= 64 then {
            result = result * STAGE1_XRT_MATH_TWO_POW_64
            e -= 64
        } else if e >= 32 then {
            result = result * STAGE1_XRT_MATH_TWO_POW_32
            e -= 32
        } else if e >= 16 then {
            result = result * STAGE1_XRT_MATH_TWO_POW_16
            e -= 16
        } else if e >= 8 then {
            result = result * STAGE1_XRT_MATH_TWO_POW_8
            e -= 8
        } else if e >= 4 then {
            result = result * STAGE1_XRT_MATH_TWO_POW_4
            e -= 4
        } else if e >= 2 then {
            result = result * STAGE1_XRT_MATH_TWO_POW_2
            e -= 2
        } else {
            result = result * STAGE1_XRT_MATH_TWO_POW_1
            e -= 1
        }
    }
    while e < 0 {
        if e <= -512 then {
            result = result * STAGE1_XRT_MATH_TWO_POW_M512
            e += 512
        } else if e <= -256 then {
            result = result * STAGE1_XRT_MATH_TWO_POW_M256
            e += 256
        } else if e <= -128 then {
            result = result * STAGE1_XRT_MATH_TWO_POW_M128
            e += 128
        } else if e <= -64 then {
            result = result * STAGE1_XRT_MATH_TWO_POW_M64
            e += 64
        } else if e <= -32 then {
            result = result * STAGE1_XRT_MATH_TWO_POW_M32
            e += 32
        } else if e <= -16 then {
            result = result * STAGE1_XRT_MATH_TWO_POW_M16
            e += 16
        } else if e <= -8 then {
            result = result * STAGE1_XRT_MATH_TWO_POW_M8
            e += 8
        } else if e <= -4 then {
            result = result * STAGE1_XRT_MATH_TWO_POW_M4
            e += 4
        } else if e <= -2 then {
            result = result * STAGE1_XRT_MATH_TWO_POW_M2
            e += 2
        } else {
            result = result * STAGE1_XRT_MATH_TWO_POW_M1
            e += 1
        }
    }
    return result
}

// ---------------------------------------------------------------- bit conversion

// Convert a float to its signed 64-bit IEEE-754 binary64 bit pattern.
// Negative bit patterns are represented in two's complement (matching the
// runtime's `_runtime_binary_f64_bits_from_double`).
function stage1_xrt_math_internal_to_bits(value: float) -> integer {
    if value != value then {
        return STAGE1_XRT_MATH_CANONICAL_NAN_BITS
    }
    let negative = value < 0.0 or (value == 0.0 and 1.0 / value < 0.0)
    let magnitude = stage1_xrt_math_internal_abs(value)
    if magnitude == 0.0 then {
        if negative then {
            return STAGE1_XRT_MATH_SIGN_BIT
        }
        return 0
    }
    if magnitude - magnitude != 0.0 then {
        if negative then {
            return STAGE1_XRT_MATH_NEG_INF_BITS
        }
        return STAGE1_XRT_MATH_POS_INF_BITS
    }
    // Normalize magnitude = m * 2^e with m in [0.5, 1).
    let mutable m = magnitude
    let mutable e = 0
    while m >= 1.0 {
        if m >= STAGE1_XRT_MATH_TWO_POW_512 then {
            m = m * STAGE1_XRT_MATH_TWO_POW_M512
            e += 512
        } else if m >= STAGE1_XRT_MATH_TWO_POW_256 then {
            m = m * STAGE1_XRT_MATH_TWO_POW_M256
            e += 256
        } else if m >= STAGE1_XRT_MATH_TWO_POW_128 then {
            m = m * STAGE1_XRT_MATH_TWO_POW_M128
            e += 128
        } else if m >= STAGE1_XRT_MATH_TWO_POW_64 then {
            m = m * STAGE1_XRT_MATH_TWO_POW_M64
            e += 64
        } else if m >= STAGE1_XRT_MATH_TWO_POW_32 then {
            m = m * STAGE1_XRT_MATH_TWO_POW_M32
            e += 32
        } else if m >= STAGE1_XRT_MATH_TWO_POW_16 then {
            m = m * STAGE1_XRT_MATH_TWO_POW_M16
            e += 16
        } else if m >= STAGE1_XRT_MATH_TWO_POW_8 then {
            m = m * STAGE1_XRT_MATH_TWO_POW_M8
            e += 8
        } else if m >= STAGE1_XRT_MATH_TWO_POW_4 then {
            m = m * STAGE1_XRT_MATH_TWO_POW_M4
            e += 4
        } else if m >= STAGE1_XRT_MATH_TWO_POW_2 then {
            m = m * STAGE1_XRT_MATH_TWO_POW_M2
            e += 2
        } else {
            m = m * STAGE1_XRT_MATH_TWO_POW_M1
            e += 1
        }
    }
    while m < 0.5 {
        if m < STAGE1_XRT_MATH_TWO_POW_M512 then {
            m = m * STAGE1_XRT_MATH_TWO_POW_512
            e -= 512
        } else if m < STAGE1_XRT_MATH_TWO_POW_M256 then {
            m = m * STAGE1_XRT_MATH_TWO_POW_256
            e -= 256
        } else if m < STAGE1_XRT_MATH_TWO_POW_M128 then {
            m = m * STAGE1_XRT_MATH_TWO_POW_128
            e -= 128
        } else if m < STAGE1_XRT_MATH_TWO_POW_M64 then {
            m = m * STAGE1_XRT_MATH_TWO_POW_64
            e -= 64
        } else if m < STAGE1_XRT_MATH_TWO_POW_M32 then {
            m = m * STAGE1_XRT_MATH_TWO_POW_32
            e -= 32
        } else if m < STAGE1_XRT_MATH_TWO_POW_M16 then {
            m = m * STAGE1_XRT_MATH_TWO_POW_16
            e -= 16
        } else if m < STAGE1_XRT_MATH_TWO_POW_M8 then {
            m = m * STAGE1_XRT_MATH_TWO_POW_8
            e -= 8
        } else if m < STAGE1_XRT_MATH_TWO_POW_M4 then {
            m = m * STAGE1_XRT_MATH_TWO_POW_4
            e -= 4
        } else if m < STAGE1_XRT_MATH_TWO_POW_M2 then {
            m = m * STAGE1_XRT_MATH_TWO_POW_2
            e -= 2
        } else {
            m = m * STAGE1_XRT_MATH_TWO_POW_1
            e -= 1
        }
    }
    // m in [0.5, 1); m * 2^53 is an exact integer in [2^52, 2^53).
    let m53 = (m * STAGE1_XRT_MATH_TWO_POW_53_FLOAT) as integer
    let biased = e + 1022
    let mutable bits = 0
    if biased <= 0 then {
        let shift = -1021 - e
        bits = m53 >> shift
    } else {
        let fraction = m53 - STAGE1_XRT_MATH_TWO_POW_52
        bits = (biased << 52) | fraction
    }
    if negative then {
        bits = bits | STAGE1_XRT_MATH_SIGN_BIT
    }
    return bits
}

// Convert a signed 64-bit IEEE-754 bit pattern to a float.  Any NaN pattern
// becomes an X NaN (canonicalized when observed/boxed).
function stage1_xrt_math_internal_from_bits(bits: integer) -> float {
    let negative = bits < 0
    let abs_bits = bits & STAGE1_XRT_MATH_ABS_MASK
    let exp_field = (abs_bits >> 52) & 2047
    let fraction = abs_bits & STAGE1_XRT_MATH_FRAC_MASK
    if exp_field == 2047 then {
        if fraction != 0 then {
            return stage1_xrt_math_internal_nan()
        }
        return stage1_xrt_math_internal_inf(negative)
    }
    if exp_field == 0 then {
        if fraction == 0 then {
            return stage1_xrt_math_internal_signed_zero(negative)
        }
        // Exact: fraction * 2^-1074 is representable and 5e-324 is 2^-1074.
        let value = (fraction as float) * 5e-324
        if negative then {
            return -value
        }
        return value
    }
    let mantissa = 1.0 + (fraction as float) / STAGE1_XRT_MATH_TWO_POW_52_FLOAT
    let value = stage1_xrt_math_internal_scale_pow2(mantissa, exp_field - 1023)
    if negative then {
        return -value
    }
    return value
}

function stage1_xrt_math_internal_bit_length(value: integer) -> integer {
    let mutable v = value
    let mutable n = 0
    while v > 0 {
        v = v >> 1
        n += 1
    }
    return n
}

// Decompose positive finite abs_bits into (mantissa, exponent) with
// value = mantissa * 2^exponent and mantissa in [2^52, 2^53).
function stage1_xrt_math_internal_decompose_abs(abs_bits: integer) -> (integer, integer) {
    let exp_field = (abs_bits >> 52) & 2047
    let fraction = abs_bits & STAGE1_XRT_MATH_FRAC_MASK
    if exp_field == 0 then {
        if fraction == 0 then {
            return (0, 0)
        }
        let shift = 53 - stage1_xrt_math_internal_bit_length(fraction)
        let mantissa = fraction << shift
        let exponent = -1074 - shift
        return (mantissa, exponent)
    }
    let mantissa = STAGE1_XRT_MATH_TWO_POW_52 + fraction
    let exponent = exp_field - 1075
    return (mantissa, exponent)
}

// ---------------------------------------------------------------- classification

function stage1_xrt_math_math_is_nan(value: float) -> boolean {
    return value != value
}

function stage1_xrt_math_math_is_infinite(value: float) -> boolean {
    if value != value then {
        return false
    }
    return value - value != 0.0
}

function stage1_xrt_math_math_is_finite(value: float) -> boolean {
    if value != value then {
        return false
    }
    return value - value == 0.0
}

function stage1_xrt_math_math_is_normal(value: float) -> boolean {
    let bits = stage1_xrt_math_internal_to_bits(value) & STAGE1_XRT_MATH_ABS_MASK
    let exp_field = (bits >> 52) & 2047
    return exp_field >= 1 and exp_field <= 2046
}

function stage1_xrt_math_math_is_subnormal(value: float) -> boolean {
    let bits = stage1_xrt_math_internal_to_bits(value) & STAGE1_XRT_MATH_ABS_MASK
    let exp_field = (bits >> 52) & 2047
    let fraction = bits & STAGE1_XRT_MATH_FRAC_MASK
    return exp_field == 0 and fraction != 0
}

function stage1_xrt_math_math_is_nan_bits(bits: integer) -> boolean {
    let abs_bits = bits & STAGE1_XRT_MATH_ABS_MASK
    let exp_field = (abs_bits >> 52) & 2047
    let fraction = abs_bits & STAGE1_XRT_MATH_FRAC_MASK
    return exp_field == 2047 and fraction != 0
}

function stage1_xrt_math_math_is_infinite_bits(bits: integer) -> boolean {
    let abs_bits = bits & STAGE1_XRT_MATH_ABS_MASK
    let exp_field = (abs_bits >> 52) & 2047
    let fraction = abs_bits & STAGE1_XRT_MATH_FRAC_MASK
    return exp_field == 2047 and fraction == 0
}

function stage1_xrt_math_math_is_signaling_bits(bits: integer) -> boolean {
    let abs_bits = bits & STAGE1_XRT_MATH_ABS_MASK
    let exp_field = (abs_bits >> 52) & 2047
    let fraction = abs_bits & STAGE1_XRT_MATH_FRAC_MASK
    if exp_field != 2047 or fraction == 0 then {
        return false
    }
    // Quiet bit is bit 51 of the significand.
    let quiet = (abs_bits >> 51) & 1
    return quiet == 0
}

function stage1_xrt_math_math_is_quiet_nan_bits(bits: integer) -> boolean {
    let abs_bits = bits & STAGE1_XRT_MATH_ABS_MASK
    let exp_field = (abs_bits >> 52) & 2047
    let fraction = abs_bits & STAGE1_XRT_MATH_FRAC_MASK
    if exp_field != 2047 or fraction == 0 then {
        return false
    }
    let quiet = (abs_bits >> 51) & 1
    return quiet == 1
}

function stage1_xrt_math_math_signbit_bits(bits: integer) -> boolean {
    return bits < 0
}

// X canonicalizes every NaN float value to a positive quiet NaN, so this is
// always false for float inputs; use math_is_signaling_bits for raw bits.
function stage1_xrt_math_math_is_signaling(value: float) -> boolean {
    let bits = stage1_xrt_math_internal_to_bits(value)
    return stage1_xrt_math_math_is_signaling_bits(bits)
}

function stage1_xrt_math_math_signbit(value: float) -> boolean {
    return stage1_xrt_math_internal_to_bits(value) < 0
}

function stage1_xrt_math_math_fpclassify(value: float) -> integer {
    let abs_bits = stage1_xrt_math_internal_to_bits(value) & STAGE1_XRT_MATH_ABS_MASK
    let exp_field = (abs_bits >> 52) & 2047
    let fraction = abs_bits & STAGE1_XRT_MATH_FRAC_MASK
    if exp_field == 2047 then {
        if fraction != 0 then {
            return STAGE1_XRT_MATH_FP_NAN
        }
        return STAGE1_XRT_MATH_FP_INFINITE
    }
    if exp_field == 0 then {
        if fraction == 0 then {
            return STAGE1_XRT_MATH_FP_ZERO
        }
        return STAGE1_XRT_MATH_FP_SUBNORMAL
    }
    return STAGE1_XRT_MATH_FP_NORMAL
}

function stage1_xrt_math_math_inf(sign: integer) -> float {
    return stage1_xrt_math_internal_inf(sign < 0)
}

function stage1_xrt_math_math_nan() -> float {
    return stage1_xrt_math_internal_nan()
}

function stage1_xrt_math_math_canonicalize(value: float) -> float {
    if value != value then {
        return stage1_xrt_math_internal_nan()
    }
    return value
}

function stage1_xrt_math_math_to_bits(value: float) -> integer {
    return stage1_xrt_math_internal_to_bits(value)
}

function stage1_xrt_math_math_from_bits(bits: integer) -> float {
    return stage1_xrt_math_internal_from_bits(bits)
}

// ---------------------------------------------------------------- sign and ordering

function stage1_xrt_math_math_copysign(a: float, b: float) -> float {
    if a != a then {
        return stage1_xrt_math_internal_nan()
    }
    let bits_a = stage1_xrt_math_internal_to_bits(a)
    let bits_b = stage1_xrt_math_internal_to_bits(b)
    let result_bits = (bits_a & STAGE1_XRT_MATH_ABS_MASK) | (bits_b & STAGE1_XRT_MATH_SIGN_BIT)
    return stage1_xrt_math_internal_from_bits(result_bits)
}

function stage1_xrt_math_internal_total_order(a: float, b: float, by_magnitude: boolean) -> integer {
    let mutable ua = stage1_xrt_math_internal_to_bits(a)
    let mutable ub = stage1_xrt_math_internal_to_bits(b)
    if by_magnitude then {
        ua = ua & STAGE1_XRT_MATH_ABS_MASK
        ub = ub & STAGE1_XRT_MATH_ABS_MASK
    }
    let sa = ua < 0
    let sb = ub < 0
    if sa != sb then {
        if ua == STAGE1_XRT_MATH_INT64_MIN then {
            return -1
        }
        if ub == STAGE1_XRT_MATH_INT64_MIN then {
            return 1
        }
        if sa then {
            return -1
        }
        return 1
    }
    if ua == ub then {
        return 0
    }
    if not sa then {
        if ua < ub then {
            return -1
        }
        return 1
    }
    if ua < ub then {
        return 1
    }
    return -1
}

function stage1_xrt_math_math_totalorder(a: float, b: float) -> integer {
    return stage1_xrt_math_internal_total_order(a, b, false)
}

function stage1_xrt_math_math_totalordermag(a: float, b: float) -> integer {
    return stage1_xrt_math_internal_total_order(a, b, true)
}

// ---------------------------------------------------------------- nextafter family

function stage1_xrt_math_math_nextafter(a: float, b: float) -> float {
    if a != a or b != b then {
        return stage1_xrt_math_internal_nan()
    }
    if a == b then {
        return b
    }
    if a == 0.0 then {
        let negative = stage1_xrt_math_internal_to_bits(b) < 0
        let mutable bits = 1
        if negative then {
            bits = bits | STAGE1_XRT_MATH_SIGN_BIT
        }
        return stage1_xrt_math_internal_from_bits(bits)
    }
    let ua = stage1_xrt_math_internal_to_bits(a)
    let negative_a = ua < 0
    let toward_larger = b > a
    let mutable bits = ua
    if toward_larger then {
        if ua == STAGE1_XRT_MATH_POS_INF_BITS then {
            return a
        }
        if negative_a then {
            bits = ua - 1
        } else {
            bits = ua + 1
        }
    } else {
        if ua == STAGE1_XRT_MATH_NEG_INF_BITS then {
            return a
        }
        if negative_a then {
            bits = ua + 1
        } else {
            bits = ua - 1
        }
    }
    return stage1_xrt_math_internal_from_bits(bits)
}

function stage1_xrt_math_math_nexttoward(a: float, b: float) -> float {
    // The runtime's _runtime_math_nexttoward calls nextafter on binary64.
    return stage1_xrt_math_math_nextafter(a, b)
}

function stage1_xrt_math_math_nextup(value: float) -> float {
    return stage1_xrt_math_math_nextafter(value, stage1_xrt_math_internal_inf(false))
}

function stage1_xrt_math_math_nextdown(value: float) -> float {
    return stage1_xrt_math_math_nextafter(value, stage1_xrt_math_internal_inf(true))
}

// ---------------------------------------------------------------- ldexp

function stage1_xrt_math_math_ldexp(value: float, exponent: integer) -> float {
    if value != value then {
        return stage1_xrt_math_internal_nan()
    }
    if value - value != 0.0 then {
        return value
    }
    if value == 0.0 then {
        return value
    }
    let bits = stage1_xrt_math_internal_to_bits(value)
    let negative = bits < 0
    // Bound the exponent before adding to the decomposed exponent.
    if exponent > 4096 then {
        return stage1_xrt_math_internal_inf(negative)
    }
    if exponent < -4096 then {
        return stage1_xrt_math_internal_signed_zero(negative)
    }
    let abs_bits = bits & STAGE1_XRT_MATH_ABS_MASK
    let (mantissa, binary_exp) = stage1_xrt_math_internal_decompose_abs(abs_bits)
    let scaled_exp = binary_exp + exponent
    if scaled_exp > 971 then {
        return stage1_xrt_math_internal_inf(negative)
    }
    if scaled_exp >= -1074 then {
        let biased = scaled_exp + 1075
        let fraction = mantissa - STAGE1_XRT_MATH_TWO_POW_52
        let mutable result_bits = (biased << 52) | fraction
        if negative then {
            result_bits = result_bits | STAGE1_XRT_MATH_SIGN_BIT
        }
        return stage1_xrt_math_internal_from_bits(result_bits)
    }
    let shift = -1074 - scaled_exp
    if shift >= 54 then {
        return stage1_xrt_math_internal_signed_zero(negative)
    }
    // 1 <= shift <= 53: round mantissa / 2^shift to nearest even.
    let q = mantissa >> shift
    let mask = (1 << shift) - 1
    let rem = mantissa & mask
    let half = 1 << (shift - 1)
    let mutable rounded = q
    if rem > half then {
        rounded = q + 1
    } else if rem == half then {
        if (q & 1) != 0 then {
            rounded = q + 1
        }
    }
    if rounded == 0 then {
        return stage1_xrt_math_internal_signed_zero(negative)
    }
    // rounded == 2^52 is the smallest normal (biased exponent 1, fraction 0),
    // whose raw bits equal 2^52 as well.
    let mutable result_bits = rounded
    if negative then {
        result_bits = result_bits | STAGE1_XRT_MATH_SIGN_BIT
    }
    return stage1_xrt_math_internal_from_bits(result_bits)
}

function stage1_xrt_math_math_ldexp_checked(value: float, exponent: integer) -> Result<float, Stage1XrtMathError> {
    if exponent < STAGE1_XRT_MATH_INT32_MIN or exponent > STAGE1_XRT_MATH_INT32_MAX then {
        return Result.error(problem: stage1_xrt_math_internal_error(
            Stage1XrtMathErrorKind.invalid_argument,
            "ldexp exponent " + string(exponent) + " is outside the C int range"))
    }
    if value != value then {
        return Result.ok(value: value)
    }
    if value - value != 0.0 or value == 0.0 then {
        return Result.ok(value: value)
    }
    let result = stage1_xrt_math_math_ldexp(value, exponent)
    if result - result != 0.0 then {
        return Result.error(problem: stage1_xrt_math_internal_error(
            Stage1XrtMathErrorKind.overflow,
            "ldexp result overflows binary64"))
    }
    if result == 0.0 then {
        return Result.error(problem: stage1_xrt_math_internal_error(
            Stage1XrtMathErrorKind.underflow,
            "ldexp result underflows to zero"))
    }
    return Result.ok(value: result)
}

// ---------------------------------------------------------------- exponent decomposition

function stage1_xrt_math_math_ilogb(value: float) -> integer {
    let bits = stage1_xrt_math_internal_to_bits(value) & STAGE1_XRT_MATH_ABS_MASK
    let exp_field = (bits >> 52) & 2047
    let fraction = bits & STAGE1_XRT_MATH_FRAC_MASK
    if exp_field == 2047 then {
        return 2147483647
    }
    if exp_field == 0 then {
        if fraction == 0 then {
            return -2147483648
        }
        return stage1_xrt_math_internal_bit_length(fraction) - 1 - 1074
    }
    return exp_field - 1023
}

function stage1_xrt_math_math_llogb(value: float) -> integer {
    return stage1_xrt_math_math_ilogb(value)
}

function stage1_xrt_math_math_logb(value: float) -> float {
    if value != value then {
        return stage1_xrt_math_internal_nan()
    }
    if value - value != 0.0 then {
        return stage1_xrt_math_internal_inf(false)
    }
    if value == 0.0 then {
        return stage1_xrt_math_internal_inf(true)
    }
    return stage1_xrt_math_math_ilogb(value) as float
}

function stage1_xrt_math_math_frexp_frac(value: float) -> float {
    let bits = stage1_xrt_math_internal_to_bits(value)
    let abs_bits = bits & STAGE1_XRT_MATH_ABS_MASK
    let exp_field = (abs_bits >> 52) & 2047
    let fraction = abs_bits & STAGE1_XRT_MATH_FRAC_MASK
    if exp_field == 2047 then {
        if fraction != 0 then {
            return stage1_xrt_math_internal_nan()
        }
        return value
    }
    if exp_field == 0 and fraction == 0 then {
        return value
    }
    let (mantissa, _) = stage1_xrt_math_internal_decompose_abs(abs_bits)
    let result = (mantissa as float) / STAGE1_XRT_MATH_TWO_POW_53_FLOAT
    if bits < 0 then {
        return -result
    }
    return result
}

function stage1_xrt_math_math_frexp_exp(value: float) -> integer {
    let abs_bits = stage1_xrt_math_internal_to_bits(value) & STAGE1_XRT_MATH_ABS_MASK
    let exp_field = (abs_bits >> 52) & 2047
    let fraction = abs_bits & STAGE1_XRT_MATH_FRAC_MASK
    if exp_field == 2047 then {
        return -1
    }
    if exp_field == 0 and fraction == 0 then {
        return 0
    }
    let (_, binary_exp) = stage1_xrt_math_internal_decompose_abs(abs_bits)
    return binary_exp + 53
}

function stage1_xrt_math_math_modf_int(value: float) -> float {
    if value != value then {
        return stage1_xrt_math_internal_nan()
    }
    if value - value != 0.0 then {
        return value
    }
    if value == 0.0 then {
        return value
    }
    return stage1_xrt_math_math_trunc(value)
}

function stage1_xrt_math_math_modf_frac(value: float) -> float {
    if value != value then {
        return stage1_xrt_math_internal_nan()
    }
    if value - value != 0.0 then {
        let negative = stage1_xrt_math_internal_to_bits(value) < 0
        return stage1_xrt_math_internal_signed_zero(negative)
    }
    if value == 0.0 then {
        return value
    }
    let negative = value < 0.0
    let magnitude = stage1_xrt_math_internal_abs(value)
    if magnitude >= STAGE1_XRT_MATH_TWO_POW_52_FLOAT then {
        return stage1_xrt_math_internal_signed_zero(negative)
    }
    let integral = stage1_xrt_math_math_trunc(value)
    let difference = value - integral
    if difference == 0.0 then {
        return stage1_xrt_math_internal_signed_zero(negative)
    }
    return difference
}

// ---------------------------------------------------------------- rounding

function stage1_xrt_math_math_trunc(value: float) -> float {
    if value != value then {
        return stage1_xrt_math_internal_nan()
    }
    if value - value != 0.0 then {
        return value
    }
    if value == 0.0 then {
        return value
    }
    let negative = value < 0.0
    let magnitude = stage1_xrt_math_internal_abs(value)
    if magnitude >= STAGE1_XRT_MATH_TWO_POW_52_FLOAT then {
        return value
    }
    let whole = magnitude as integer
    let result = whole as float
    if negative then {
        if result == 0.0 then {
            return stage1_xrt_math_internal_signed_zero(true)
        }
        return -result
    }
    return result
}

function stage1_xrt_math_math_floor(value: float) -> float {
    if value != value then {
        return stage1_xrt_math_internal_nan()
    }
    if value - value != 0.0 or value == 0.0 then {
        return value
    }
    let truncated = stage1_xrt_math_math_trunc(value)
    if value < 0.0 and truncated != value then {
        return truncated - 1.0
    }
    return truncated
}

function stage1_xrt_math_math_ceil(value: float) -> float {
    if value != value then {
        return stage1_xrt_math_internal_nan()
    }
    if value - value != 0.0 or value == 0.0 then {
        return value
    }
    let truncated = stage1_xrt_math_math_trunc(value)
    if value > 0.0 and truncated != value then {
        return truncated + 1.0
    }
    return truncated
}

function stage1_xrt_math_math_round(value: float) -> float {
    if value != value then {
        return stage1_xrt_math_internal_nan()
    }
    if value - value != 0.0 or value == 0.0 then {
        return value
    }
    let truncated = stage1_xrt_math_math_trunc(value)
    let difference = value - truncated
    let magnitude = stage1_xrt_math_internal_abs(difference)
    if magnitude >= 0.5 then {
        if value > 0.0 then {
            return truncated + 1.0
        }
        return truncated - 1.0
    }
    return truncated
}

function stage1_xrt_math_internal_round_ties_even(value: float) -> float {
    if value != value then {
        return stage1_xrt_math_internal_nan()
    }
    if value - value != 0.0 or value == 0.0 then {
        return value
    }
    let truncated = stage1_xrt_math_math_trunc(value)
    let difference = value - truncated
    let magnitude = stage1_xrt_math_internal_abs(difference)
    if magnitude > 0.5 then {
        if value > 0.0 then {
            return truncated + 1.0
        }
        return truncated - 1.0
    }
    if magnitude < 0.5 then {
        return truncated
    }
    // Exact tie: keep the even integer (truncated is integral or signed zero).
    let truncated_magnitude = stage1_xrt_math_internal_abs(truncated)
    let parity = (truncated_magnitude as integer) & 1
    if parity != 0 then {
        if value > 0.0 then {
            return truncated + 1.0
        }
        return truncated - 1.0
    }
    return truncated
}

function stage1_xrt_math_math_nearbyint(value: float) -> float {
    return stage1_xrt_math_internal_round_ties_even(value)
}

function stage1_xrt_math_math_rint(value: float) -> float {
    return stage1_xrt_math_internal_round_ties_even(value)
}

function stage1_xrt_math_math_roundeven(value: float) -> float {
    return stage1_xrt_math_internal_round_ties_even(value)
}

function stage1_xrt_math_math_round_mode(value: float, mode: integer) -> float {
    if mode == 1 then {
        return stage1_xrt_math_math_floor(value)
    }
    if mode == 2 then {
        return stage1_xrt_math_math_ceil(value)
    }
    if mode == 3 then {
        return stage1_xrt_math_math_trunc(value)
    }
    if mode == 4 then {
        return stage1_xrt_math_math_round(value)
    }
    return stage1_xrt_math_internal_round_ties_even(value)
}

// Total integer rounding matching the current Windows UCRT runtime behavior
// for out-of-range/NaN/Inf (see header); checked variants report errors.
function stage1_xrt_math_internal_to_int64_total(rounded: float) -> integer {
    if rounded >= STAGE1_XRT_MATH_TWO_POW_63 then {
        if rounded == STAGE1_XRT_MATH_TWO_POW_63 then {
            return STAGE1_XRT_MATH_INT64_MIN
        }
        return 0
    }
    if rounded < -STAGE1_XRT_MATH_TWO_POW_63 then {
        return 0
    }
    return rounded as integer
}

function stage1_xrt_math_math_lrint(value: float) -> integer {
    if value != value then {
        return 0
    }
    if value - value != 0.0 then {
        return 0
    }
    let rounded = stage1_xrt_math_internal_round_ties_even(value)
    return stage1_xrt_math_internal_to_int64_total(rounded)
}

function stage1_xrt_math_math_llrint(value: float) -> integer {
    return stage1_xrt_math_math_lrint(value)
}

function stage1_xrt_math_math_lround(value: float) -> integer {
    if value != value then {
        return 0
    }
    if value - value != 0.0 then {
        return 0
    }
    let rounded = stage1_xrt_math_math_round(value)
    return stage1_xrt_math_internal_to_int64_total(rounded)
}

function stage1_xrt_math_math_llround(value: float) -> integer {
    return stage1_xrt_math_math_lround(value)
}

function stage1_xrt_math_internal_to_int64_checked(rounded: float) -> Result<integer, Stage1XrtMathError> {
    if rounded < -STAGE1_XRT_MATH_TWO_POW_63 or rounded >= STAGE1_XRT_MATH_TWO_POW_63 then {
        return Result.error(problem: stage1_xrt_math_internal_error(
            Stage1XrtMathErrorKind.overflow,
            "rounded value is outside the signed 64-bit integer range"))
    }
    return Result.ok(value: rounded as integer)
}

function stage1_xrt_math_internal_rint_checked(value: float, operation: string) -> Result<integer, Stage1XrtMathError> {
    if value != value then {
        return Result.error(problem: stage1_xrt_math_internal_error(
            Stage1XrtMathErrorKind.domain,
            operation + ": NaN input"))
    }
    if value - value != 0.0 then {
        return Result.error(problem: stage1_xrt_math_internal_error(
            Stage1XrtMathErrorKind.domain,
            operation + ": infinite input"))
    }
    let rounded = stage1_xrt_math_internal_round_ties_even(value)
    return stage1_xrt_math_internal_to_int64_checked(rounded)
}

function stage1_xrt_math_internal_round_checked(value: float, operation: string) -> Result<integer, Stage1XrtMathError> {
    if value != value then {
        return Result.error(problem: stage1_xrt_math_internal_error(
            Stage1XrtMathErrorKind.domain,
            operation + ": NaN input"))
    }
    if value - value != 0.0 then {
        return Result.error(problem: stage1_xrt_math_internal_error(
            Stage1XrtMathErrorKind.domain,
            operation + ": infinite input"))
    }
    let rounded = stage1_xrt_math_math_round(value)
    return stage1_xrt_math_internal_to_int64_checked(rounded)
}

function stage1_xrt_math_math_lrint_checked(value: float) -> Result<integer, Stage1XrtMathError> {
    return stage1_xrt_math_internal_rint_checked(value, "lrint")
}

function stage1_xrt_math_math_llrint_checked(value: float) -> Result<integer, Stage1XrtMathError> {
    return stage1_xrt_math_internal_rint_checked(value, "llrint")
}

function stage1_xrt_math_math_lround_checked(value: float) -> Result<integer, Stage1XrtMathError> {
    return stage1_xrt_math_internal_round_checked(value, "lround")
}

function stage1_xrt_math_math_llround_checked(value: float) -> Result<integer, Stage1XrtMathError> {
    return stage1_xrt_math_internal_round_checked(value, "llround")
}

// ---------------------------------------------------------------- basic arithmetic

function stage1_xrt_math_math_add(a: float, b: float) -> float {
    return stage1_xrt_math_internal_canonicalize(a + b)
}

function stage1_xrt_math_math_sub(a: float, b: float) -> float {
    return stage1_xrt_math_internal_canonicalize(a - b)
}

function stage1_xrt_math_math_mul(a: float, b: float) -> float {
    return stage1_xrt_math_internal_canonicalize(a * b)
}

function stage1_xrt_math_math_div(a: float, b: float) -> float {
    return stage1_xrt_math_internal_canonicalize(a / b)
}

function stage1_xrt_math_math_fdim(a: float, b: float) -> float {
    if a != a or b != b then {
        return stage1_xrt_math_internal_nan()
    }
    if a > b then {
        return a - b
    }
    return 0.0
}

function stage1_xrt_math_math_maximum(a: float, b: float) -> float {
    if a != a or b != b then {
        return stage1_xrt_math_internal_nan()
    }
    if a >= b then {
        return a
    }
    return b
}

function stage1_xrt_math_math_minimum(a: float, b: float) -> float {
    if a != a or b != b then {
        return stage1_xrt_math_internal_nan()
    }
    if a <= b then {
        return a
    }
    return b
}

function stage1_xrt_math_math_maximum_mag(a: float, b: float) -> float {
    if a != a or b != b then {
        return stage1_xrt_math_internal_nan()
    }
    let fa = stage1_xrt_math_internal_abs(a)
    let fb = stage1_xrt_math_internal_abs(b)
    if fa > fb then {
        return a
    }
    if fb > fa then {
        return b
    }
    return stage1_xrt_math_math_maximum(a, b)
}

function stage1_xrt_math_math_minimum_mag(a: float, b: float) -> float {
    if a != a or b != b then {
        return stage1_xrt_math_internal_nan()
    }
    let fa = stage1_xrt_math_internal_abs(a)
    let fb = stage1_xrt_math_internal_abs(b)
    if fa < fb then {
        return a
    }
    if fb < fa then {
        return b
    }
    return stage1_xrt_math_math_minimum(a, b)
}

// ---------------------------------------------------------------- exact modulo core

// Divide N = ma * 2^(ea-eb) by mb (precondition ma, mb in [2^52, 2^53),
// ea >= eb).  Returns (r, q_low) where r = N mod mb and
// q_low = floor(N / mb) mod 2^31.
function stage1_xrt_math_internal_mod_core(ma: integer, ea: integer, mb: integer, eb: integer) -> (integer, integer) {
    let mutable remainder = 0
    let mutable quotient_low = 0
    let mutable bitpos = 52
    while bitpos >= 0 {
        let bit = (ma >> bitpos) & 1
        remainder = (remainder << 1) | bit
        quotient_low = (quotient_low << 1) & 2147483647
        if remainder >= mb then {
            remainder = remainder - mb
            quotient_low = quotient_low | 1
        }
        bitpos -= 1
    }
    let mutable shift = ea - eb
    while shift > 0 {
        remainder = remainder << 1
        quotient_low = (quotient_low << 1) & 2147483647
        if remainder >= mb then {
            remainder = remainder - mb
            quotient_low = quotient_low | 1
        }
        shift -= 1
    }
    return (remainder, quotient_low)
}

// Compare 2*A and B for positive normalized A = ma*2^ea, B = mb*2^eb.
// Returns -1, 0, or 1.
function stage1_xrt_math_internal_compare_twice_a_b(ma: integer, ea: integer, mb: integer, eb: integer) -> integer {
    if ea + 1 < eb then {
        return -1
    }
    if ea + 1 > eb then {
        return 1
    }
    if ma < mb then {
        return -1
    }
    if ma > mb then {
        return 1
    }
    return 0
}

function stage1_xrt_math_math_fmod(a: float, b: float) -> float {
    if a != a or b != b then {
        return stage1_xrt_math_internal_nan()
    }
    if a - a != 0.0 then {
        return stage1_xrt_math_internal_nan()
    }
    if b == 0.0 then {
        return stage1_xrt_math_internal_nan()
    }
    if b - b != 0.0 then {
        return a
    }
    if a == 0.0 then {
        return a
    }
    let bits_a = stage1_xrt_math_internal_to_bits(a)
    let bits_b = stage1_xrt_math_internal_to_bits(b)
    let negative_a = bits_a < 0
    let abs_a = bits_a & STAGE1_XRT_MATH_ABS_MASK
    let abs_b = bits_b & STAGE1_XRT_MATH_ABS_MASK
    if abs_a < abs_b then {
        return a
    }
    if abs_a == abs_b then {
        return stage1_xrt_math_internal_signed_zero(negative_a)
    }
    let (ma, ea) = stage1_xrt_math_internal_decompose_abs(abs_a)
    let (mb, eb) = stage1_xrt_math_internal_decompose_abs(abs_b)
    let (remainder, _) = stage1_xrt_math_internal_mod_core(ma, ea, mb, eb)
    if remainder == 0 then {
        return stage1_xrt_math_internal_signed_zero(negative_a)
    }
    let magnitude = stage1_xrt_math_math_ldexp(remainder as float, eb)
    if negative_a then {
        return -magnitude
    }
    return magnitude
}

function stage1_xrt_math_math_remainder(a: float, b: float) -> float {
    if a != a or b != b then {
        return stage1_xrt_math_internal_nan()
    }
    if a - a != 0.0 then {
        return stage1_xrt_math_internal_nan()
    }
    if b == 0.0 then {
        return stage1_xrt_math_internal_nan()
    }
    if b - b != 0.0 then {
        return a
    }
    if a == 0.0 then {
        return a
    }
    let bits_a = stage1_xrt_math_internal_to_bits(a)
    let bits_b = stage1_xrt_math_internal_to_bits(b)
    let negative_a = bits_a < 0
    let abs_a = bits_a & STAGE1_XRT_MATH_ABS_MASK
    let abs_b = bits_b & STAGE1_XRT_MATH_ABS_MASK
    let (ma, ea) = stage1_xrt_math_internal_decompose_abs(abs_a)
    let (mb, eb) = stage1_xrt_math_internal_decompose_abs(abs_b)
    let cmp = stage1_xrt_math_internal_compare_twice_a_b(ma, ea, mb, eb)
    if cmp <= 0 then {
        // 2|a| <= |b|: nearest quotient is 0 (ties at exactly |b|/2 choose
        // even 0), so the result is a.
        return a
    }
    if ea < eb then {
        // |a| < |b| but 2|a| > |b|: nearest quotient magnitude is 1, so the
        // result is -(sign of a) * (|b| - |a|).  Sterbenz makes |b|-|a| exact.
        let magnitude_a = stage1_xrt_math_internal_from_bits(abs_a)
        let magnitude_b = stage1_xrt_math_internal_from_bits(abs_b)
        let difference = magnitude_b - magnitude_a
        if negative_a then {
            return difference
        }
        return -difference
    }
    let (remainder, quotient_low) = stage1_xrt_math_internal_mod_core(ma, ea, mb, eb)
    let twice_remainder = remainder * 2
    let mutable use_upper = false
    if twice_remainder > mb then {
        use_upper = true
    } else if twice_remainder == mb then {
        if (quotient_low & 1) != 0 then {
            use_upper = true
        }
    }
    if not use_upper then {
        if remainder == 0 then {
            return stage1_xrt_math_internal_signed_zero(negative_a)
        }
        let magnitude = stage1_xrt_math_math_ldexp(remainder as float, eb)
        if negative_a then {
            return -magnitude
        }
        return magnitude
    }
    let upper_remainder = mb - remainder
    let magnitude = stage1_xrt_math_math_ldexp(upper_remainder as float, eb)
    if negative_a then {
        return magnitude
    }
    return -magnitude
}

function stage1_xrt_math_math_remquo_rem(a: float, b: float) -> float {
    return stage1_xrt_math_math_remainder(a, b)
}

function stage1_xrt_math_math_remquo_quo(a: float, b: float) -> integer {
    if a != a or b != b then {
        return 0
    }
    if a - a != 0.0 then {
        return 0
    }
    if b == 0.0 then {
        return 0
    }
    if b - b != 0.0 then {
        return 0
    }
    if a == 0.0 then {
        return 0
    }
    let bits_a = stage1_xrt_math_internal_to_bits(a)
    let bits_b = stage1_xrt_math_internal_to_bits(b)
    let negative_a = bits_a < 0
    let negative_b = bits_b < 0
    let abs_a = bits_a & STAGE1_XRT_MATH_ABS_MASK
    let abs_b = bits_b & STAGE1_XRT_MATH_ABS_MASK
    let (ma, ea) = stage1_xrt_math_internal_decompose_abs(abs_a)
    let (mb, eb) = stage1_xrt_math_internal_decompose_abs(abs_b)
    let cmp = stage1_xrt_math_internal_compare_twice_a_b(ma, ea, mb, eb)
    let mutable quotient_low = 0
    if cmp > 0 then {
        if ea < eb then {
            quotient_low = 1
        } else {
            let (remainder, q_low) = stage1_xrt_math_internal_mod_core(ma, ea, mb, eb)
            quotient_low = q_low
            let twice_remainder = remainder * 2
            if twice_remainder > mb then {
                quotient_low = (quotient_low + 1) & 2147483647
            } else if twice_remainder == mb then {
                if (quotient_low & 1) != 0 then {
                    quotient_low = (quotient_low + 1) & 2147483647
                }
            }
        }
    }
    if quotient_low == 0 then {
        return 0
    }
    if negative_a != negative_b then {
        return -quotient_low
    }
    return quotient_low
}

// ---------------------------------------------------------------- square root

function stage1_xrt_math_math_sqrt(value: float) -> float {
    if value != value then {
        return stage1_xrt_math_internal_nan()
    }
    if value == 0.0 then {
        return value
    }
    let bits = stage1_xrt_math_internal_to_bits(value)
    if bits < 0 then {
        // Negative finite values and -Inf both produce NaN; -0 was handled.
        return stage1_xrt_math_internal_nan()
    }
    let abs_bits = bits & STAGE1_XRT_MATH_ABS_MASK
    let exp_field = (abs_bits >> 52) & 2047
    if exp_field == 2047 then {
        return value
    }
    let (mantissa, binary_exp) = stage1_xrt_math_internal_decompose_abs(abs_bits)
    // x = M * 2^(2k), with M in [2^52, 2^54) and integer k.
    let mutable big_m = mantissa
    let mutable k = 0
    if binary_exp % 2 == 0 then {
        big_m = mantissa
        k = binary_exp / 2
    } else {
        big_m = mantissa * 2
        k = (binary_exp - 1) / 2
    }
    // Compute floor(sqrt(big_m * 2^52)) by binary longhand square root.
    // The radicand has 106 bits = 53 two-bit pairs: the 54 bits of big_m
    // (pairs j=52..26) followed by 52 zero bits (pairs j=25..0).
    let mutable remainder = 0
    let mutable root = 0
    let mutable j = 52
    while j >= 0 {
        let mutable pair = 0
        if j >= 26 then {
            pair = (big_m >> (2 * j - 52)) & 3
        }
        remainder = (remainder << 2) | pair
        root = root << 1
        let trial = (root << 1) | 1
        if remainder >= trial then {
            remainder = remainder - trial
            root = root + 1
        }
        j -= 1
    }
    // sqrt(N) can never be exactly halfway between consecutive integers
    // because (k + 0.5)^2 = k^2 + k + 0.25 is not an integer.  Round up iff
    // remainder > root.
    if remainder > root then {
        root = root + 1
    }
    let mutable biased = k + 1049
    if root >= STAGE1_XRT_MATH_TWO_POW_53 then {
        root = root >> 1
        biased += 1
    }
    let fraction = root - STAGE1_XRT_MATH_TWO_POW_52
    let result_bits = (biased << 52) | fraction
    return stage1_xrt_math_internal_from_bits(result_bits)
}

function stage1_xrt_math_math_rsqrt(value: float) -> float {
    return stage1_xrt_math_internal_canonicalize(1.0 / stage1_xrt_math_math_sqrt(value))
}

// ================================================================ wave 8
// Pure-X transcendental functions (see header notes for method/accuracy).

// ---------------------------------------------------------------- wave 8 constants

constant STAGE1_XRT_MATH_LN2_HI = 0.6931471804855391
constant STAGE1_XRT_MATH_LN2_LO = 7.440617110012397e-11
constant STAGE1_XRT_MATH_INV_LN2 = 1.4426950408889634
constant STAGE1_XRT_MATH_INV_LN10_HI = 0.4342944819032518
constant STAGE1_XRT_MATH_INV_LN10_LO = 1.098319650216765e-17
constant STAGE1_XRT_MATH_PI = 3.141592653589793
constant STAGE1_XRT_MATH_PIO2 = 1.5707963267948966
constant STAGE1_XRT_MATH_PIO4 = 0.7853981633974483
constant STAGE1_XRT_MATH_THREE_PIO4 = 2.356194490192345
constant STAGE1_XRT_MATH_SQRT2 = 1.4142135623730951
constant STAGE1_XRT_MATH_TAN_PI8 = 0.41421356237309503
constant STAGE1_XRT_MATH_FMA_LIMBS = 112

// Taylor coefficients: 1/n! for n = 2..16 (index 0 is 1/2!).
constant STAGE1_XRT_MATH_EXP_COEFF: [float] = [
    0.5, 0.16666666666666666, 0.041666666666666664, 0.008333333333333333,
    0.001388888888888889, 0.0001984126984126984, 2.48015873015873e-05,
    2.7557319223985893e-06, 2.755731922398589e-07, 2.505210838544172e-08,
    2.08767569878681e-09, 1.6059043836821613e-10, 1.1470745597729725e-11,
    7.647163731819816e-13, 4.779477332387385e-14
]

// atanh coefficients: 1/(2k+1) for k = 1..13 (index 0 is 1/3).
constant STAGE1_XRT_MATH_LOG_COEFF: [float] = [
    0.3333333333333333, 0.2, 0.14285714285714285, 0.1111111111111111,
    0.09090909090909091, 0.07692307692307693, 0.06666666666666667,
    0.058823529411764705, 0.05263157894736842, 0.047619047619047616,
    0.043478260869565216, 0.04, 0.037037037037037035
]

// sin coefficients: (-1)^k/(2k+1)! for k = 1..9 (index 0 is -1/3!).
constant STAGE1_XRT_MATH_SIN_COEFF: [float] = [
    -0.16666666666666666, 0.008333333333333333, -0.0001984126984126984,
    2.7557319223985893e-06, -2.505210838544172e-08, 1.6059043836821613e-10,
    -7.647163731819816e-13, 2.8114572543455206e-15, -8.22063524662433e-18
]

// cos coefficients: (-1)^k/(2k)! for k = 1..10 (index 0 is -1/2!).
constant STAGE1_XRT_MATH_COS_COEFF: [float] = [
    -0.5, 0.041666666666666664, -0.001388888888888889, 2.48015873015873e-05,
    -2.755731922398589e-07, 2.08767569878681e-09, -1.1470745597729725e-11,
    4.779477332387385e-14, -1.5619206968586225e-16, 4.110317623312165e-19
]

// atan coefficients: (-1)^k/(2k+1) for k = 1..26 (index 0 is -1/3).
constant STAGE1_XRT_MATH_ATAN_COEFF: [float] = [
    -0.3333333333333333, 0.2, -0.14285714285714285, 0.1111111111111111,
    -0.09090909090909091, 0.07692307692307693, -0.06666666666666667,
    0.058823529411764705, -0.05263157894736842, 0.047619047619047616,
    -0.043478260869565216, 0.04, -0.037037037037037035, 0.034482758620689655,
    -0.03225806451612903, 0.030303030303030304, -0.02857142857142857,
    0.02702702702702703, -0.02564102564102564, 0.024390243902439025,
    -0.023255813953488372, 0.022222222222222223, -0.02127659574468085,
    0.02040816326530612, -0.0196078431372549, 0.018867924528301886
]

// First 1280 bits after the binary point of 2/pi, packed 32 bits per word
// (first bit is the MSB of word 0).
constant STAGE1_XRT_MATH_TWO_OVER_PI_CHUNKS: [integer] = [
    2734261102, 1313084713, 4230436817, 4113882560, 3680671129, 1011060801,
    4266746795, 3736847713, 3072618042, 1112396512, 105459434, 164729372,
    4263373596, 2972297022, 3900847605, 784024708, 3919343654, 3026157121,
    965858873, 2203269620, 2625920907, 3187222587, 536385535, 3724908559,
    4012839307, 1510632735, 1832287951, 667617719, 1330003814, 2657085997,
    1965537991, 3957715323, 1023883767, 2320667370, 1811636145, 529358088,
    1443049542, 4235946923, 4040145952, 2599695901
]

// ---------------------------------------------------------------- double-double helpers

function stage1_xrt_math_internal_two_sum(a: float, b: float) -> (float, float) {
    let s = a + b
    let bb = s - a
    let err = (a - (s - bb)) + (b - bb)
    return (s, err)
}

function stage1_xrt_math_internal_quick_two_sum(a: float, b: float) -> (float, float) {
    let s = a + b
    let err = b - (s - a)
    return (s, err)
}

// Dekker two-product; callers keep |a|, |b| away from overflow/underflow.
function stage1_xrt_math_internal_two_prod(a: float, b: float) -> (float, float) {
    let p = a * b
    let ca = 134217729.0 * a
    let ahi = ca - (ca - a)
    let alo = a - ahi
    let cb = 134217729.0 * b
    let bhi = cb - (cb - b)
    let blo = b - bhi
    let err = ((ahi * bhi - p) + ahi * blo + alo * bhi) + alo * blo
    return (p, err)
}

function stage1_xrt_math_internal_dd_add_d(ah: float, al: float, b: float) -> (float, float) {
    let (s, e0) = stage1_xrt_math_internal_two_sum(ah, b)
    let e = e0 + al
    return stage1_xrt_math_internal_quick_two_sum(s, e)
}

function stage1_xrt_math_internal_dd_mul_d(ah: float, al: float, b: float) -> (float, float) {
    let (p, e0) = stage1_xrt_math_internal_two_prod(ah, b)
    let e = e0 + al * b
    return stage1_xrt_math_internal_quick_two_sum(p, e)
}

function stage1_xrt_math_internal_dd_mul_dd(ah: float, al: float, bh: float, bl: float) -> (float, float) {
    let (p, e0) = stage1_xrt_math_internal_two_prod(ah, bh)
    let e = e0 + (ah * bl + al * bh)
    return stage1_xrt_math_internal_quick_two_sum(p, e)
}

// ---------------------------------------------------------------- logarithm

// Natural logarithm in double-double precision.  Precondition: x is positive
// and finite (including subnormals).  Returns (hi, lo) approximating ln(x).
function stage1_xrt_math_internal_log_dd(x: float) -> (float, float) {
    let bits = stage1_xrt_math_internal_to_bits(x) & STAGE1_XRT_MATH_ABS_MASK
    let (mantissa, binary_exp) = stage1_xrt_math_internal_decompose_abs(bits)
    let mutable ee = binary_exp + 52
    let mutable m = (mantissa as float) / STAGE1_XRT_MATH_TWO_POW_52_FLOAT
    if m > STAGE1_XRT_MATH_SQRT2 then {
        m = m * 0.5
        ee += 1
    }
    let f = m - 1.0
    // m + 1 can round; keep its exact split so t stays double-double accurate.
    let (den_hi, den_lo) = stage1_xrt_math_internal_two_sum(m, 1.0)
    let t_hi = f / den_hi
    let (p, pe) = stage1_xrt_math_internal_two_prod(t_hi, den_hi)
    let rem = ((f - p) - pe) - t_hi * den_lo
    let t_lo = rem / den_hi
    let (sh, sl) = stage1_xrt_math_internal_dd_mul_dd(t_hi, t_lo, t_hi, t_lo)
    let mutable ph = STAGE1_XRT_MATH_LOG_COEFF[12]
    let mutable pl = 0.0
    let mutable i = 11
    while i >= 0 {
        let (mh, ml) = stage1_xrt_math_internal_dd_mul_dd(ph, pl, sh, sl)
        let (ah, al) = stage1_xrt_math_internal_dd_add_d(mh, ml, STAGE1_XRT_MATH_LOG_COEFF[i])
        ph = ah
        pl = al
        i -= 1
    }
    let (fh0, fl0) = stage1_xrt_math_internal_dd_mul_dd(ph, pl, sh, sl)
    let (fh, fl) = stage1_xrt_math_internal_dd_add_d(fh0, fl0, 1.0)
    let (lmh0, lml0) = stage1_xrt_math_internal_dd_mul_dd(t_hi, t_lo, fh, fl)
    let lmh = lmh0 * 2.0
    let lml = lml0 * 2.0
    let ef = ee as float
    let (hi, lo0) = stage1_xrt_math_internal_two_sum(ef * STAGE1_XRT_MATH_LN2_HI, lmh)
    let lo = lo0 + lml + ef * STAGE1_XRT_MATH_LN2_LO
    return stage1_xrt_math_internal_quick_two_sum(hi, lo)
}

function stage1_xrt_math_math_log(x: float) -> float {
    if x != x then {
        return stage1_xrt_math_internal_nan()
    }
    if x < 0.0 then {
        return stage1_xrt_math_internal_nan()
    }
    if x == 0.0 then {
        return stage1_xrt_math_internal_inf(true)
    }
    if x - x != 0.0 then {
        return x
    }
    let (hi, lo) = stage1_xrt_math_internal_log_dd(x)
    return hi + lo
}

function stage1_xrt_math_math_log10(x: float) -> float {
    if x != x then {
        return stage1_xrt_math_internal_nan()
    }
    if x < 0.0 then {
        return stage1_xrt_math_internal_nan()
    }
    if x == 0.0 then {
        return stage1_xrt_math_internal_inf(true)
    }
    if x - x != 0.0 then {
        return x
    }
    let (hi, lo) = stage1_xrt_math_internal_log_dd(x)
    let (ph, pl) = stage1_xrt_math_internal_dd_mul_dd(
        hi, lo, STAGE1_XRT_MATH_INV_LN10_HI, STAGE1_XRT_MATH_INV_LN10_LO)
    return ph + pl
}

// ---------------------------------------------------------------- exponential

function stage1_xrt_math_internal_exp_poly(r: float) -> float {
    let mutable p = STAGE1_XRT_MATH_EXP_COEFF[14]
    let mutable i = 13
    while i >= 0 {
        p = p * r + STAGE1_XRT_MATH_EXP_COEFF[i]
        i -= 1
    }
    return 1.0 + r + (r * r) * p
}

// exp(zh + zl) with zl a small correction; zh must be finite.
function stage1_xrt_math_internal_exp_core(zh: float, zl: float) -> float {
    if zh > 709.782712893384 then {
        return stage1_xrt_math_internal_inf(false)
    }
    if zh < -745.1332191019411 then {
        return stage1_xrt_math_internal_signed_zero(false)
    }
    let k = stage1_xrt_math_math_nearbyint(zh * STAGE1_XRT_MATH_INV_LN2) as integer
    let kf = k as float
    let r = ((zh - kf * STAGE1_XRT_MATH_LN2_HI) - kf * STAGE1_XRT_MATH_LN2_LO) + zl
    let er = stage1_xrt_math_internal_exp_poly(r)
    return stage1_xrt_math_math_ldexp(er, k)
}

function stage1_xrt_math_math_exp(x: float) -> float {
    if x != x then {
        return stage1_xrt_math_internal_nan()
    }
    return stage1_xrt_math_internal_exp_core(x, 0.0)
}

// ---------------------------------------------------------------- power

function stage1_xrt_math_internal_is_integer(y: float) -> boolean {
    if y != y then {
        return false
    }
    if y - y != 0.0 then {
        return false
    }
    let ay = stage1_xrt_math_internal_abs(y)
    if ay >= STAGE1_XRT_MATH_TWO_POW_52_FLOAT then {
        return true
    }
    return stage1_xrt_math_math_floor(ay) == ay
}

function stage1_xrt_math_internal_is_odd_integer(y: float) -> boolean {
    if not stage1_xrt_math_internal_is_integer(y) then {
        return false
    }
    let ay = stage1_xrt_math_internal_abs(y)
    if ay >= STAGE1_XRT_MATH_TWO_POW_53_FLOAT then {
        return false
    }
    return ((ay as integer) & 1) != 0
}

function stage1_xrt_math_math_pow(x: float, y: float) -> float {
    if y == 0.0 then {
        return 1.0
    }
    if x == 1.0 then {
        return 1.0
    }
    if x != x or y != y then {
        return stage1_xrt_math_internal_nan()
    }
    if y == 1.0 then {
        return x
    }
    let x_negative = stage1_xrt_math_internal_to_bits(x) < 0
    if x == 0.0 then {
        let odd = stage1_xrt_math_internal_is_odd_integer(y)
        if y > 0.0 then {
            if odd and x_negative then {
                return stage1_xrt_math_internal_signed_zero(true)
            }
            return stage1_xrt_math_internal_signed_zero(false)
        }
        if odd and x_negative then {
            return stage1_xrt_math_internal_inf(true)
        }
        return stage1_xrt_math_internal_inf(false)
    }
    let x_infinite = x - x != 0.0
    let y_infinite = y - y != 0.0
    if x_infinite and not y_infinite then {
        if y > 0.0 then {
            if x_negative and stage1_xrt_math_internal_is_odd_integer(y) then {
                return stage1_xrt_math_internal_inf(true)
            }
            return stage1_xrt_math_internal_inf(false)
        }
        if x_negative and stage1_xrt_math_internal_is_odd_integer(y) then {
            return stage1_xrt_math_internal_signed_zero(true)
        }
        return stage1_xrt_math_internal_signed_zero(false)
    }
    if y_infinite then {
        let ax = stage1_xrt_math_internal_abs(x)
        if y > 0.0 then {
            if ax > 1.0 then {
                return stage1_xrt_math_internal_inf(false)
            }
            if ax < 1.0 then {
                return stage1_xrt_math_internal_signed_zero(false)
            }
            return 1.0
        }
        if ax > 1.0 then {
            return stage1_xrt_math_internal_signed_zero(false)
        }
        if ax < 1.0 then {
            return stage1_xrt_math_internal_inf(false)
        }
        return 1.0
    }
    // Finite x and y; y != 0, 1; x != 0, 1; x may be negative.
    let mutable negate_result = false
    let mutable ax = x
    if x < 0.0 then {
        if not stage1_xrt_math_internal_is_integer(y) then {
            return stage1_xrt_math_internal_nan()
        }
        negate_result = stage1_xrt_math_internal_is_odd_integer(y)
        ax = -x
    }
    // x = -1 (the only way ax == 1 here; x == 1 was handled above).  Keep
    // this exact so huge integer exponents never reach the log/two_prod path.
    if ax == 1.0 then {
        if negate_result then {
            return -1.0
        }
        return 1.0
    }
    let (lh, ll) = stage1_xrt_math_internal_log_dd(ax)
    let rough = y * lh
    if rough > 746.0 then {
        if negate_result then {
            return stage1_xrt_math_internal_inf(true)
        }
        return stage1_xrt_math_internal_inf(false)
    }
    if rough < -746.0 then {
        if negate_result then {
            return stage1_xrt_math_internal_signed_zero(true)
        }
        return stage1_xrt_math_internal_signed_zero(false)
    }
    let (zh, zl) = stage1_xrt_math_internal_dd_mul_d(lh, ll, y)
    let magnitude = stage1_xrt_math_internal_exp_core(zh, zl)
    if negate_result then {
        return -magnitude
    }
    return magnitude
}

// ---------------------------------------------------------------- trigonometric

// 27-bit window of 2/pi starting at 1-based bit position `start` (bits before
// 1 or beyond 1280 read as zero).
function stage1_xrt_math_internal_two_over_pi_window(start: integer, count: integer) -> integer {
    let mutable result = 0
    let mutable i = 0
    while i < count {
        let pos = start + i
        result = result << 1
        if pos >= 1 and pos <= 1280 then {
            let idx = (pos - 1) / 32
            let bit_in = (pos - 1) % 32
            result = result | ((STAGE1_XRT_MATH_TWO_OVER_PI_CHUNKS[idx] >> (31 - bit_in)) & 1)
        }
        i += 1
    }
    return result
}

function stage1_xrt_math_internal_trig_limb_bit(limbs: [integer], pos: integer) -> integer {
    if pos < 0 or pos >= 216 then {
        return 0
    }
    let limb = pos / 27
    let off = pos % 27
    return (limbs[limb] >> off) & 1
}

// Reduce positive finite ax >= pi/4 to (quadrant, r) with quadrant in 0..3 and
// r = ax - quadrant*pi/2 in [-pi/4, pi/4].  Uses exact 216-bit fixed-point
// arithmetic against the 1280-bit 2/pi table.
function stage1_xrt_math_internal_trig_reduce(ax: float) -> (integer, float) {
    let bits = stage1_xrt_math_internal_to_bits(ax) & STAGE1_XRT_MATH_ABS_MASK
    let exp_field = (bits >> 52) & 2047
    let frac = bits & STAGE1_XRT_MATH_FRAC_MASK
    let mantissa = STAGE1_XRT_MATH_TWO_POW_52 + frac
    let e = exp_field - 1075
    let j_start = e - 1
    let l7 = stage1_xrt_math_internal_two_over_pi_window(j_start, 27)
    let l6 = stage1_xrt_math_internal_two_over_pi_window(j_start + 27, 27)
    let l5 = stage1_xrt_math_internal_two_over_pi_window(j_start + 54, 27)
    let l4 = stage1_xrt_math_internal_two_over_pi_window(j_start + 81, 27)
    let l3 = stage1_xrt_math_internal_two_over_pi_window(j_start + 108, 27)
    let l2 = stage1_xrt_math_internal_two_over_pi_window(j_start + 135, 27)
    let l1 = stage1_xrt_math_internal_two_over_pi_window(j_start + 162, 27)
    let l0 = stage1_xrt_math_internal_two_over_pi_window(j_start + 189, 27)
    let m0 = mantissa & 134217727
    let m1 = mantissa >> 27
    let p0 = l0 * m0
    let p1 = l0 * m1 + l1 * m0
    let p2 = l1 * m1 + l2 * m0
    let p3 = l2 * m1 + l3 * m0
    let p4 = l3 * m1 + l4 * m0
    let p5 = l4 * m1 + l5 * m0
    let p6 = l5 * m1 + l6 * m0
    let p7 = l6 * m1 + l7 * m0
    let c0 = p0 >> 27
    let t0 = p0 & 134217727
    let q1 = p1 + c0
    let c1 = q1 >> 27
    let t1 = q1 & 134217727
    let q2 = p2 + c1
    let c2 = q2 >> 27
    let t2 = q2 & 134217727
    let q3 = p3 + c2
    let c3 = q3 >> 27
    let t3 = q3 & 134217727
    let q4 = p4 + c3
    let c4 = q4 >> 27
    let t4 = q4 & 134217727
    let q5 = p5 + c4
    let c5 = q5 >> 27
    let t5 = q5 & 134217727
    let q6 = p6 + c5
    let c6 = q6 >> 27
    let t6 = q6 & 134217727
    let q7 = p7 + c6
    let t7 = q7 & 134217727
    let mutable quadrant = (t7 >> 25) & 3
    let mutable x0 = t0
    let mutable x1 = t1
    let mutable x2 = t2
    let mutable x3 = t3
    let mutable x4 = t4
    let mutable x5 = t5
    let mutable x6 = t6
    let mutable x7 = t7 & 33554431
    let negative = ((x7 >> 24) & 1) == 1
    if negative then {
        quadrant = (quadrant + 1) & 3
        // Magnitude is 2^214 - frac, in base-2^27 limbs.
        let mutable borrow = 0
        let d0 = 0 - x0 - borrow
        if d0 < 0 then {
            x0 = d0 + 134217728
            borrow = 1
        } else {
            x0 = d0
            borrow = 0
        }
        let d1 = 0 - x1 - borrow
        if d1 < 0 then {
            x1 = d1 + 134217728
            borrow = 1
        } else {
            x1 = d1
            borrow = 0
        }
        let d2 = 0 - x2 - borrow
        if d2 < 0 then {
            x2 = d2 + 134217728
            borrow = 1
        } else {
            x2 = d2
            borrow = 0
        }
        let d3 = 0 - x3 - borrow
        if d3 < 0 then {
            x3 = d3 + 134217728
            borrow = 1
        } else {
            x3 = d3
            borrow = 0
        }
        let d4 = 0 - x4 - borrow
        if d4 < 0 then {
            x4 = d4 + 134217728
            borrow = 1
        } else {
            x4 = d4
            borrow = 0
        }
        let d5 = 0 - x5 - borrow
        if d5 < 0 then {
            x5 = d5 + 134217728
            borrow = 1
        } else {
            x5 = d5
            borrow = 0
        }
        let d6 = 0 - x6 - borrow
        if d6 < 0 then {
            x6 = d6 + 134217728
            borrow = 1
        } else {
            x6 = d6
            borrow = 0
        }
        x7 = 33554432 - x7 - borrow
    }
    let limbs = [x0, x1, x2, x3, x4, x5, x6, x7]
    let mutable b = 0
    let mutable li = 7
    while li >= 0 {
        if b == 0 and limbs[li] != 0 then {
            b = li * 27 + stage1_xrt_math_internal_bit_length(limbs[li])
        }
        li -= 1
    }
    if b == 0 then {
        return (quadrant, 0.0)
    }
    let mutable top = 0
    let mutable ti = 0
    while ti < 53 {
        top = (top << 1) | stage1_xrt_math_internal_trig_limb_bit(limbs, b - 1 - ti)
        ti += 1
    }
    let shift = b - 53
    let mutable round_up = false
    if shift > 0 then {
        if stage1_xrt_math_internal_trig_limb_bit(limbs, shift - 1) == 1 then {
            let mutable sticky = false
            let mutable ki = 0
            while ki < shift - 1 {
                if stage1_xrt_math_internal_trig_limb_bit(limbs, ki) == 1 then {
                    sticky = true
                }
                ki += 1
            }
            if sticky or (top & 1) != 0 then {
                round_up = true
            }
        }
    } else {
        top = top << (53 - b)
    }
    let mutable biased = b + 808
    if round_up then {
        top += 1
        if top == 9007199254740992 then {
            top = top >> 1
            biased += 1
        }
    }
    let dbits = (biased << 52) | (top - 4503599627370496)
    let mutable value = stage1_xrt_math_internal_from_bits(dbits)
    if negative then {
        value = -value
    }
    return (quadrant, value * STAGE1_XRT_MATH_PIO2)
}

function stage1_xrt_math_internal_sin_kernel(r: float) -> float {
    let s = r * r
    let mutable p = STAGE1_XRT_MATH_SIN_COEFF[8]
    let mutable i = 7
    while i >= 0 {
        p = p * s + STAGE1_XRT_MATH_SIN_COEFF[i]
        i -= 1
    }
    return r + (r * s) * p
}

function stage1_xrt_math_internal_cos_kernel(r: float) -> float {
    let s = r * r
    let mutable p = STAGE1_XRT_MATH_COS_COEFF[9]
    let mutable i = 8
    while i >= 0 {
        p = p * s + STAGE1_XRT_MATH_COS_COEFF[i]
        i -= 1
    }
    return 1.0 + s * p
}

function stage1_xrt_math_math_sin(x: float) -> float {
    if x != x then {
        return stage1_xrt_math_internal_nan()
    }
    if x - x != 0.0 then {
        return stage1_xrt_math_internal_nan()
    }
    if x == 0.0 then {
        return x
    }
    let ax = stage1_xrt_math_internal_abs(x)
    if ax < STAGE1_XRT_MATH_PIO4 then {
        return stage1_xrt_math_internal_sin_kernel(x)
    }
    let (quadrant, r) = stage1_xrt_math_internal_trig_reduce(ax)
    let s = stage1_xrt_math_internal_sin_kernel(r)
    let c = stage1_xrt_math_internal_cos_kernel(r)
    let mutable res = 0.0
    if quadrant == 0 then {
        res = s
    } else if quadrant == 1 then {
        res = c
    } else if quadrant == 2 then {
        res = -s
    } else {
        res = -c
    }
    if x < 0.0 then {
        return -res
    }
    return res
}

function stage1_xrt_math_math_cos(x: float) -> float {
    if x != x then {
        return stage1_xrt_math_internal_nan()
    }
    if x - x != 0.0 then {
        return stage1_xrt_math_internal_nan()
    }
    if x == 0.0 then {
        return 1.0
    }
    let ax = stage1_xrt_math_internal_abs(x)
    if ax < STAGE1_XRT_MATH_PIO4 then {
        return stage1_xrt_math_internal_cos_kernel(ax)
    }
    let (quadrant, r) = stage1_xrt_math_internal_trig_reduce(ax)
    let s = stage1_xrt_math_internal_sin_kernel(r)
    let c = stage1_xrt_math_internal_cos_kernel(r)
    if quadrant == 0 then {
        return c
    }
    if quadrant == 1 then {
        return -s
    }
    if quadrant == 2 then {
        return -c
    }
    return s
}

function stage1_xrt_math_math_tan(x: float) -> float {
    if x != x then {
        return stage1_xrt_math_internal_nan()
    }
    if x - x != 0.0 then {
        return stage1_xrt_math_internal_nan()
    }
    if x == 0.0 then {
        return x
    }
    let ax = stage1_xrt_math_internal_abs(x)
    let mutable res = 0.0
    if ax < STAGE1_XRT_MATH_PIO4 then {
        res = stage1_xrt_math_internal_sin_kernel(ax) / stage1_xrt_math_internal_cos_kernel(ax)
    } else {
        let (quadrant, r) = stage1_xrt_math_internal_trig_reduce(ax)
        let s = stage1_xrt_math_internal_sin_kernel(r)
        let c = stage1_xrt_math_internal_cos_kernel(r)
        if quadrant == 0 or quadrant == 2 then {
            res = s / c
        } else {
            res = -c / s
        }
    }
    if x < 0.0 then {
        return -res
    }
    return res
}

// ---------------------------------------------------------------- inverse trig and hypot

function stage1_xrt_math_internal_atan_core(t: float) -> float {
    let s = t * t
    let mutable p = STAGE1_XRT_MATH_ATAN_COEFF[25]
    let mutable i = 24
    while i >= 0 {
        p = p * s + STAGE1_XRT_MATH_ATAN_COEFF[i]
        i -= 1
    }
    return t + (t * s) * p
}

function stage1_xrt_math_math_atan(x: float) -> float {
    if x != x then {
        return stage1_xrt_math_internal_nan()
    }
    if x == 0.0 then {
        return x
    }
    let ax = stage1_xrt_math_internal_abs(x)
    let mutable res = 0.0
    if ax > 1.0 then {
        let t = 1.0 / ax
        if t > STAGE1_XRT_MATH_TAN_PI8 then {
            let u = (t - 1.0) / (t + 1.0)
            res = STAGE1_XRT_MATH_PIO2 - (STAGE1_XRT_MATH_PIO4 + stage1_xrt_math_internal_atan_core(u))
        } else {
            res = STAGE1_XRT_MATH_PIO2 - stage1_xrt_math_internal_atan_core(t)
        }
    } else if ax > STAGE1_XRT_MATH_TAN_PI8 then {
        let u = (ax - 1.0) / (ax + 1.0)
        res = STAGE1_XRT_MATH_PIO4 + stage1_xrt_math_internal_atan_core(u)
    } else {
        res = stage1_xrt_math_internal_atan_core(ax)
    }
    if x < 0.0 then {
        return -res
    }
    return res
}

// |x| <= 0.5
function stage1_xrt_math_internal_asin_core(x: float) -> float {
    return stage1_xrt_math_math_atan(x / stage1_xrt_math_math_sqrt(1.0 - x * x))
}

function stage1_xrt_math_math_asin(x: float) -> float {
    if x != x then {
        return stage1_xrt_math_internal_nan()
    }
    if x > 1.0 or x < -1.0 then {
        return stage1_xrt_math_internal_nan()
    }
    if x == 0.0 then {
        return x
    }
    let ax = stage1_xrt_math_internal_abs(x)
    let mutable res = 0.0
    if ax == 1.0 then {
        res = STAGE1_XRT_MATH_PIO2
    } else if ax <= 0.5 then {
        res = stage1_xrt_math_internal_asin_core(ax)
    } else {
        let t = stage1_xrt_math_math_sqrt((1.0 - ax) * 0.5)
        res = STAGE1_XRT_MATH_PIO2 - 2.0 * stage1_xrt_math_internal_asin_core(t)
    }
    if x < 0.0 then {
        return -res
    }
    return res
}

function stage1_xrt_math_math_acos(x: float) -> float {
    if x != x then {
        return stage1_xrt_math_internal_nan()
    }
    if x > 1.0 or x < -1.0 then {
        return stage1_xrt_math_internal_nan()
    }
    if x == 1.0 then {
        return 0.0
    }
    if x == -1.0 then {
        return STAGE1_XRT_MATH_PI
    }
    let ax = stage1_xrt_math_internal_abs(x)
    if ax <= 0.5 then {
        return STAGE1_XRT_MATH_PIO2 - stage1_xrt_math_internal_asin_core(x)
    }
    if x > 0.0 then {
        return 2.0 * stage1_xrt_math_internal_asin_core(stage1_xrt_math_math_sqrt((1.0 - x) * 0.5))
    }
    return STAGE1_XRT_MATH_PI - 2.0 * stage1_xrt_math_internal_asin_core(stage1_xrt_math_math_sqrt((1.0 + x) * 0.5))
}

function stage1_xrt_math_math_atan2(y: float, x: float) -> float {
    if x != x or y != y then {
        return stage1_xrt_math_internal_nan()
    }
    let x_negative = stage1_xrt_math_internal_to_bits(x) < 0
    let y_negative = stage1_xrt_math_internal_to_bits(y) < 0
    if x == 0.0 and y == 0.0 then {
        if x_negative then {
            if y_negative then {
                return -STAGE1_XRT_MATH_PI
            }
            return STAGE1_XRT_MATH_PI
        }
        return y
    }
    if x - x != 0.0 then {
        if x > 0.0 then {
            if y - y != 0.0 then {
                if y_negative then {
                    return -STAGE1_XRT_MATH_PIO4
                }
                return STAGE1_XRT_MATH_PIO4
            }
            if y_negative then {
                return stage1_xrt_math_internal_signed_zero(true)
            }
            return stage1_xrt_math_internal_signed_zero(false)
        }
        if y - y != 0.0 then {
            if y_negative then {
                return -STAGE1_XRT_MATH_THREE_PIO4
            }
            return STAGE1_XRT_MATH_THREE_PIO4
        }
        if y_negative then {
            return -STAGE1_XRT_MATH_PI
        }
        return STAGE1_XRT_MATH_PI
    }
    if y == 0.0 then {
        if x_negative then {
            if y_negative then {
                return -STAGE1_XRT_MATH_PI
            }
            return STAGE1_XRT_MATH_PI
        }
        return y
    }
    if y - y != 0.0 then {
        if y_negative then {
            return -STAGE1_XRT_MATH_PIO2
        }
        return STAGE1_XRT_MATH_PIO2
    }
    if x == 0.0 then {
        if y_negative then {
            return -STAGE1_XRT_MATH_PIO2
        }
        return STAGE1_XRT_MATH_PIO2
    }
    let a = stage1_xrt_math_math_atan(y / x)
    if x > 0.0 then {
        return a
    }
    if y > 0.0 then {
        return a + STAGE1_XRT_MATH_PI
    }
    return a - STAGE1_XRT_MATH_PI
}

function stage1_xrt_math_math_hypot(x: float, y: float) -> float {
    let x_infinite = x == x and x - x != 0.0
    let y_infinite = y == y and y - y != 0.0
    if x_infinite or y_infinite then {
        return stage1_xrt_math_internal_inf(false)
    }
    if x != x or y != y then {
        return stage1_xrt_math_internal_nan()
    }
    let ax = stage1_xrt_math_internal_abs(x)
    let ay = stage1_xrt_math_internal_abs(y)
    let mutable big = ax
    let mutable small = ay
    if small > big then {
        let tmp = big
        big = small
        small = tmp
    }
    if big == 0.0 then {
        return 0.0
    }
    let r = small / big
    return big * stage1_xrt_math_math_sqrt(1.0 + r * r)
}

function stage1_xrt_math_math_cbrt(x: float) -> float {
    if x != x then {
        return stage1_xrt_math_internal_nan()
    }
    if x == 0.0 then {
        return x
    }
    if x - x != 0.0 then {
        return x
    }
    let negative = x < 0.0
    let ax = stage1_xrt_math_internal_abs(x)
    let bits = stage1_xrt_math_internal_to_bits(ax) & STAGE1_XRT_MATH_ABS_MASK
    let (mantissa, binary_exp) = stage1_xrt_math_internal_decompose_abs(bits)
    let m = (mantissa as float) / STAGE1_XRT_MATH_TWO_POW_52_FLOAT
    let e_total = binary_exp + 52
    let mutable k = e_total / 3
    let mutable r = e_total - 3 * k
    if r < 0 then {
        k -= 1
        r += 3
    }
    let mutable c = m
    if r == 1 then {
        c = m * 2.0
    } else if r == 2 then {
        c = m * 4.0
    }
    let mutable y = 1.0 + (c - 1.0) * 0.25
    let mutable i = 0
    while i < 8 {
        y = (2.0 * y + c / (y * y)) / 3.0
        i += 1
    }
    let mutable res = stage1_xrt_math_math_ldexp(y, k)
    if negative then {
        res = -res
    }
    return res
}

// ---------------------------------------------------------------- fused multiply-add

function stage1_xrt_math_internal_big_zero() -> [integer] {
    let mutable arr: [integer] = []
    let mutable i = 0
    while i < STAGE1_XRT_MATH_FMA_LIMBS {
        arr.push(0)
        i += 1
    }
    return arr
}

// Place the 32-bit limbs of src (little-endian) at bit offset into the zeroed
// big integer arr.  Bit ranges are disjoint, so OR is exact.
function stage1_xrt_math_internal_big_place(mutable arr: [integer], src: [integer], bit_offset: integer) {
    let ws = bit_offset / 32
    let bs = bit_offset % 32
    let mutable i = 0
    while i < src.length() {
        let chunk = src[i]
        let lo = (chunk << bs) & 4294967295
        arr[ws + i] = arr[ws + i] | lo
        if bs != 0 then {
            let hi = chunk >> (32 - bs)
            arr[ws + i + 1] = arr[ws + i + 1] | hi
        }
        i += 1
    }
}

function stage1_xrt_math_internal_big_cmp(a: [integer], b: [integer]) -> integer {
    let mutable i = STAGE1_XRT_MATH_FMA_LIMBS - 1
    while i >= 0 {
        if a[i] != b[i] then {
            if a[i] > b[i] then {
                return 1
            }
            return -1
        }
        i -= 1
    }
    return 0
}

function stage1_xrt_math_internal_big_add(a: [integer], b: [integer]) -> [integer] {
    let mutable out: [integer] = []
    let mutable carry = 0
    let mutable i = 0
    while i < STAGE1_XRT_MATH_FMA_LIMBS {
        let t = a[i] + b[i] + carry
        out.push(t & 4294967295)
        carry = t >> 32
        i += 1
    }
    return out
}

function stage1_xrt_math_internal_big_sub(a: [integer], b: [integer]) -> [integer] {
    let mutable out: [integer] = []
    let mutable borrow = 0
    let mutable i = 0
    while i < STAGE1_XRT_MATH_FMA_LIMBS {
        let mutable d = a[i] - b[i] - borrow
        if d < 0 then {
            d += 4294967296
            borrow = 1
        } else {
            borrow = 0
        }
        out.push(d)
        i += 1
    }
    return out
}

function stage1_xrt_math_internal_big_bit_length(arr: [integer]) -> integer {
    let mutable i = STAGE1_XRT_MATH_FMA_LIMBS - 1
    while i >= 0 {
        if arr[i] != 0 then {
            return i * 32 + stage1_xrt_math_internal_bit_length(arr[i])
        }
        i -= 1
    }
    return 0
}

function stage1_xrt_math_internal_big_bit(arr: [integer], pos: integer) -> integer {
    if pos < 0 or pos >= STAGE1_XRT_MATH_FMA_LIMBS * 32 then {
        return 0
    }
    let limb = pos / 32
    let off = pos % 32
    return (arr[limb] >> off) & 1
}

// Exact 106-bit product of two normalized 53-bit significands in 4 32-bit
// limbs (little-endian), via 16-bit convolution columns.
function stage1_xrt_math_internal_fma_product_limbs(mx: integer, my: integer) -> [integer] {
    let a0 = mx & 65535
    let a1 = (mx >> 16) & 65535
    let a2 = (mx >> 32) & 65535
    let a3 = mx >> 48
    let b0 = my & 65535
    let b1 = (my >> 16) & 65535
    let b2 = (my >> 32) & 65535
    let b3 = my >> 48
    let c0 = a0 * b0
    let c1 = a0 * b1 + a1 * b0
    let c2 = a0 * b2 + a1 * b1 + a2 * b0
    let c3 = a0 * b3 + a1 * b2 + a2 * b1 + a3 * b0
    let c4 = a1 * b3 + a2 * b2 + a3 * b1
    let c5 = a2 * b3 + a3 * b2
    let c6 = a3 * b3
    let r0 = c0 & 65535
    let mutable carry = c0 >> 16
    let c1b = c1 + carry
    let r1 = c1b & 65535
    carry = c1b >> 16
    let c2b = c2 + carry
    let r2 = c2b & 65535
    carry = c2b >> 16
    let c3b = c3 + carry
    let r3 = c3b & 65535
    carry = c3b >> 16
    let c4b = c4 + carry
    let r4 = c4b & 65535
    carry = c4b >> 16
    let c5b = c5 + carry
    let r5 = c5b & 65535
    carry = c5b >> 16
    let c6b = c6 + carry
    let r6 = c6b & 65535
    carry = c6b >> 16
    let r7 = carry
    return [
        r0 | (r1 << 16),
        r2 | (r3 << 16),
        r4 | (r5 << 16),
        r6 | (r7 << 16)
    ]
}

// Round exact positive magnitude mag * 2^emin to binary64 (ties to even).
function stage1_xrt_math_internal_fma_round(mag: [integer], emin: integer, negative: boolean) -> float {
    let bl = stage1_xrt_math_internal_big_bit_length(mag)
    let e_top = emin + bl - 1
    if e_top >= -1022 then {
        let shift = bl - 53
        let mutable q = 0
        if shift > 0 then {
            let mutable i = 0
            while i < 53 {
                q = (q << 1) | stage1_xrt_math_internal_big_bit(mag, bl - 1 - i)
                i += 1
            }
            if stage1_xrt_math_internal_big_bit(mag, shift - 1) == 1 then {
                let mutable sticky = false
                let mutable k = 0
                while k < shift - 1 {
                    if stage1_xrt_math_internal_big_bit(mag, k) == 1 then {
                        sticky = true
                    }
                    k += 1
                }
                if sticky or (q & 1) != 0 then {
                    q += 1
                }
            }
        } else {
            let m = mag[0] + (mag[1] << 32)
            q = m << (53 - bl)
        }
        let mutable biased = emin + bl + 1022
        if q == 9007199254740992 then {
            q = q >> 1
            biased += 1
        }
        if biased >= 2047 then {
            if negative then {
                return stage1_xrt_math_internal_inf(true)
            }
            return stage1_xrt_math_internal_inf(false)
        }
        let fraction = q - 4503599627370496
        let mutable dbits = (biased << 52) | fraction
        if negative then {
            dbits = dbits | STAGE1_XRT_MATH_SIGN_BIT
        }
        return stage1_xrt_math_internal_from_bits(dbits)
    }
    // Subnormal (or zero) result: round to a multiple of 2^-1074.
    let shift = -1074 - emin
    let mutable q = 0
    if shift <= 0 then {
        let m = mag[0] + (mag[1] << 32)
        q = m << (-shift)
    } else if shift <= bl then {
        let mutable i = 0
        while i < bl - shift {
            q = (q << 1) | stage1_xrt_math_internal_big_bit(mag, bl - 1 - i)
            i += 1
        }
        if stage1_xrt_math_internal_big_bit(mag, shift - 1) == 1 then {
            let mutable sticky = false
            let mutable k = 0
            while k < shift - 1 {
                if stage1_xrt_math_internal_big_bit(mag, k) == 1 then {
                    sticky = true
                }
                k += 1
            }
            if sticky or (q & 1) != 0 then {
                q += 1
            }
        }
    } else if shift == bl then {
        // Value in [0.5, 1) * 2^-1074: rounds to 1 iff strictly above 0.5.
        let mutable sticky = false
        let mutable k = 0
        while k < bl - 1 {
            if stage1_xrt_math_internal_big_bit(mag, k) == 1 then {
                sticky = true
            }
            k += 1
        }
        if sticky then {
            q = 1
        }
    }
    if q == 0 then {
        return stage1_xrt_math_internal_signed_zero(negative)
    }
    let mutable dbits = q
    if negative then {
        dbits = dbits | STAGE1_XRT_MATH_SIGN_BIT
    }
    return stage1_xrt_math_internal_from_bits(dbits)
}

function stage1_xrt_math_math_fma(x: float, y: float, z: float) -> float {
    if x != x or y != y or z != z then {
        return stage1_xrt_math_internal_nan()
    }
    let x_infinite = x - x != 0.0
    let y_infinite = y - y != 0.0
    let z_infinite = z - z != 0.0
    let x_zero = x == 0.0
    let y_zero = y == 0.0
    if (x_infinite and y_zero) or (y_infinite and x_zero) then {
        return stage1_xrt_math_internal_nan()
    }
    let x_negative = stage1_xrt_math_internal_to_bits(x) < 0
    let y_negative = stage1_xrt_math_internal_to_bits(y) < 0
    let product_negative = x_negative != y_negative
    if x_infinite or y_infinite then {
        if z_infinite and ((stage1_xrt_math_internal_to_bits(z) < 0) != product_negative) then {
            return stage1_xrt_math_internal_nan()
        }
        if product_negative then {
            return stage1_xrt_math_internal_inf(true)
        }
        return stage1_xrt_math_internal_inf(false)
    }
    if z_infinite then {
        return z
    }
    if x_zero or y_zero then {
        let z_negative = stage1_xrt_math_internal_to_bits(z) < 0
        if z == 0.0 then {
            if product_negative and z_negative then {
                return stage1_xrt_math_internal_signed_zero(true)
            }
            return stage1_xrt_math_internal_signed_zero(false)
        }
        return z
    }
    if z == 0.0 then {
        return x * y
    }
    let bx = stage1_xrt_math_internal_to_bits(x) & STAGE1_XRT_MATH_ABS_MASK
    let by = stage1_xrt_math_internal_to_bits(y) & STAGE1_XRT_MATH_ABS_MASK
    let bz = stage1_xrt_math_internal_to_bits(z) & STAGE1_XRT_MATH_ABS_MASK
    let (mx, ex) = stage1_xrt_math_internal_decompose_abs(bx)
    let (my, ey) = stage1_xrt_math_internal_decompose_abs(by)
    let (mz, ez) = stage1_xrt_math_internal_decompose_abs(bz)
    let z_negative = stage1_xrt_math_internal_to_bits(z) < 0
    let ep = ex + ey
    let prod = stage1_xrt_math_internal_fma_product_limbs(mx, my)
    let zlimbs = [mz & 4294967295, mz >> 32]
    let mutable emin = ep
    if ez < emin then {
        emin = ez
    }
    let a = stage1_xrt_math_internal_big_zero()
    stage1_xrt_math_internal_big_place(a, prod, ep - emin)
    let b = stage1_xrt_math_internal_big_zero()
    stage1_xrt_math_internal_big_place(b, zlimbs, ez - emin)
    let mutable mag: [integer] = []
    let mutable negative = false
    if product_negative == z_negative then {
        mag = stage1_xrt_math_internal_big_add(a, b)
        negative = product_negative
    } else {
        let cmp = stage1_xrt_math_internal_big_cmp(a, b)
        if cmp == 0 then {
            return stage1_xrt_math_internal_signed_zero(false)
        }
        if cmp > 0 then {
            mag = stage1_xrt_math_internal_big_sub(a, b)
            negative = product_negative
        } else {
            mag = stage1_xrt_math_internal_big_sub(b, a)
            negative = z_negative
        }
    }
    return stage1_xrt_math_internal_fma_round(mag, emin, negative)
}

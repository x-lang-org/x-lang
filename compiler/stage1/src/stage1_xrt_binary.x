// X stage1 runtime-core pure-X binary32/binary64 bit-pattern conversion
// prototype (module stage1_xrt_binary)
//
// STATUS: WIRED (Round 3, pure-X runtime assembly).  This module is a standalone pure-X companion to
// `compiler/stage1/src/stage1_xrt.x` implementing the four
// `_runtime_binary_*` primitives from `compiler/lib/runtime_source.ml`:
//   _runtime_binary_f32_bits_from_double
//   _runtime_binary_f32_from_bits
//   _runtime_binary_f64_bits_from_double
//   _runtime_binary_f64_from_bits
// Nothing in the compiler, stage1 self-hosting compiler, or stdlib imports it
// yet; it is only exercised by `compiler/stage1/tests/xrt_binary_smoke.x`.
//
// Design constraints:
//   - Pure X source only, zero third-party dependencies.  It imports only the
//     core stdlib `errors` module for the `Result` choice type, makes no
//     `_runtime_*` calls, and does not import `math`, `bytes`, or any other
//     module.
//   - All conversions are exact pure-X IEEE 754 bit manipulations.  X has no
//     binary32 value type, so binary32 values are produced/consumed as
//     binary64 floats plus 32-bit integer bit patterns.  Binary64 -> binary32
//     rounding is round-to-nearest, ties-to-even, exactly like the C
//     `(float)d` cast used by the runtime.
//   - Deterministic and platform-independent: no host libm, no locale, no
//     environment input, no floating-point environment mutation, and no
//     dependence on the host's floating-point rounding mode.
//
// Runtime semantics reproduced:
//   - X canonicalizes every NaN value to the positive quiet NaN bit pattern
//     0x7FF8000000000000 (XV_CANONICAL_NAN in runtime_source.ml) whenever a
//     float value is created.  Therefore:
//       * binary_f64_bits_from_double(NaN) returns 0x7FF8000000000000;
//       * binary_f64_from_bits(any NaN bit pattern, quiet or signaling,
//         either sign) returns the canonical NaN value;
//       * binary_f32_bits_from_double(NaN) returns 0x7FC00000, the canonical
//         binary32 NaN produced by C `(float)` conversion of the canonical
//         binary64 NaN;
//       * binary_f32_from_bits(any NaN bit pattern) returns the canonical
//         NaN value.
//     NaN payload and signaling bits are not preserved through X floats; this
//     matches the runtime's NaN canonicalization exactly.
//   - binary_f32_bits_from_double rounds binary64 to binary32 round-to-
//     nearest, ties-to-even, including subnormals.  Overflow rounds to
//     +/-Inf (the exact overflow midpoint 2^128 - 2^103 ties to even = Inf);
//     underflow below 2^-150 rounds to signed zero, and the exact midpoint
//     2^-150 ties to even = zero.  The result is always a nonnegative integer
//     in 0..4294967295, matching runtime `x_int((int64_t)(uint32_t)bits)`.
//   - binary_f32_from_bits masks the input to its low 32 bits (runtime casts
//     `(uint32_t)raw`), then widens the binary32 value exactly to binary64.
//   - binary_f64_from_bits reinterprets the signed 64-bit integer as an
//     IEEE 754 binary64 bit pattern (negative integers carry the sign bit).
//   - binary_f64_bits_from_double returns the signed 64-bit bit pattern
//     (negative values have the sign bit set), matching runtime
//     `x_int((int64_t)bits)`.
//
// Public API (qualified as stage1_xrt_binary.<name>; declarations carry the
// `stage1_xrt_binary_` prefix and can also be called by their full names):
//
//   Constants:
//     F32_CANONICAL_NAN_BITS = 2143289344             (0x7FC00000)
//     F64_CANONICAL_NAN_BITS = 9221120237041090560    (0x7FF8000000000000)
//     F32_SIGN_BIT = 2147483648                       (0x80000000)
//     F64_SIGN_BIT = -9223372036854775807 - 1         (0x8000000000000000)
//
//   Total runtime-compatible conversions:
//     binary_f32_bits_from_double(value: float) -> integer
//     binary_f32_from_bits(bits: integer) -> float
//     binary_f64_bits_from_double(value: float) -> integer
//     binary_f64_from_bits(bits: integer) -> float
//
//   Checked conversion:
//     binary_f32_from_bits_checked(bits: integer)
//       -> Result<float, Stage1XrtBinaryError>
//       // rejects bits outside 0..4294967295 with kind bits_out_of_range;
//       // for valid bit patterns the result is identical to
//       // binary_f32_from_bits.
//
//   Error types:
//     choice Stage1XrtBinaryErrorKind {
//       bits_out_of_range,
//     }
//     record Stage1XrtBinaryError {
//       kind: Stage1XrtBinaryErrorKind,
//       message: string,   // deterministic, prefixed "stage1_xrt_binary: "
//     }
//
// Why only f32_from_bits has a checked variant: every 64-bit integer is a
// valid binary64 bit pattern, and every X float (including NaN/Inf) is a
// valid input to the bits_from_double conversions, so the runtime primitives
// are total for correctly typed arguments.  The raw runtime f32_from_bits
// truncates via `(uint32_t)raw`; the checked wrapper offers a typed error for
// callers that want to reject out-of-range patterns instead.
//
// Honest limitations:
//   - Wired into the pure-X runtime assembly (Round 3); not yet wired into the C runtime, compiler, or stdlib.
//   - Binary32 arithmetic is out of scope; only bit conversion is provided.
//     Binary32 values are represented as binary64 floats.
//   - Rounding is implemented with exact integer bit arithmetic rather than
//     host float casts, so it does not depend on the host fenv rounding mode
//     and raises no host FP exceptions.
//   - NaN payload/signaling bits are lost (canonicalized) by design, matching
//     X runtime NaN canonicalization; there is no API to construct or inspect
//     non-canonical NaN payloads as X float values.
//   - `as integer` casts are only applied to values already proven exact
//     integers in range (significands below 2^53), so no host rounding or FP
//     exception is involved.
//   - Single-threaded and stateless; every function is a pure function of its
//     arguments (no shared mutable state between calls).

module stage1_xrt_binary

import errors

// ---------------------------------------------------------------- constants

constant STAGE1_XRT_BINARY_F32_CANONICAL_NAN_BITS = 2143289344
constant STAGE1_XRT_BINARY_F64_CANONICAL_NAN_BITS = 9221120237041090560
constant STAGE1_XRT_BINARY_F32_SIGN_BIT = 2147483648
constant STAGE1_XRT_BINARY_F64_SIGN_BIT = -9223372036854775807 - 1

constant STAGE1_XRT_BINARY_TWO_POW_52 = 4503599627370496
constant STAGE1_XRT_BINARY_TWO_POW_52_FLOAT = 4503599627370496.0
constant STAGE1_XRT_BINARY_F64_FRACTION_MASK = 4503599627370495
constant STAGE1_XRT_BINARY_F32_FRACTION_MASK = 8388607
constant STAGE1_XRT_BINARY_F32_EXPONENT_MASK = 255
constant STAGE1_XRT_BINARY_F64_EXPONENT_MASK = 2047

// Exact binary64 constants for constructing small values without host libm.
constant STAGE1_XRT_BINARY_MIN_NORMAL = 2.2250738585072014e-308
constant STAGE1_XRT_BINARY_TWO_POW_MINUS_52 = 2.220446049250313e-16
constant STAGE1_XRT_BINARY_F32_MIN_NORMAL = 1.1754943508222875e-38
constant STAGE1_XRT_BINARY_TWO_POW_MINUS_23 = 1.1920928955078125e-7

// ---------------------------------------------------------------- types

choice Stage1XrtBinaryErrorKind {
    bits_out_of_range,
}

record Stage1XrtBinaryError {
    kind: Stage1XrtBinaryErrorKind,
    message: string,
}

// ---------------------------------------------------------------- internal helpers

function stage1_xrt_binary_internal_nan() -> float {
    let zero = 0.0
    return zero / zero
}

function stage1_xrt_binary_internal_pos_inf() -> float {
    let zero = 0.0
    return 1.0 / zero
}

function stage1_xrt_binary_internal_neg_inf() -> float {
    let zero = 0.0
    return -1.0 / zero
}

// True for +Inf and -Inf (false for NaN).
function stage1_xrt_binary_internal_is_inf(value: float) -> boolean {
    if value != value then {
        return false
    }
    return value - value != 0.0
}

// Sign test: false for NaN; true for negative finite values, -Inf, and -0.0.
function stage1_xrt_binary_internal_is_negative(value: float) -> boolean {
    if value != value then {
        return false
    }
    if value == 0.0 then {
        return 1.0 / value < 0.0
    }
    return value < 0.0
}

// Exact 2^exponent for exponent in -1022..1023, built by repeated exact
// multiplication by 2.0 or 0.5.  Callers only pass exponents in that range,
// so every intermediate and final value is a normal power of two.
function stage1_xrt_binary_internal_pow2(exponent: integer) -> float {
    let mutable result = 1.0
    if exponent >= 0 then {
        let mutable index = 0
        while index < exponent {
            result = result * 2.0
            index += 1
        }
        return result
    }
    let mutable index = 0
    while index < -exponent {
        result = result * 0.5
        index += 1
    }
    return result
}

// Rounds nonnegative integer m / 2^shift to nearest, ties-to-even.
// Callers pass m < 2^53 and shift >= 0.  For shift >= 54 the halfway value
// 2^(shift-1) is at least 2^53 > m, so the result is always 0.
function stage1_xrt_binary_internal_round_shift_right(m: integer, shift: integer) -> integer {
    if shift <= 0 then {
        return m << (-shift)
    }
    if shift >= 54 then {
        return 0
    }
    let q = m >> shift
    let mask = (1 << shift) - 1
    let remainder = m & mask
    let half = 1 << (shift - 1)
    if remainder > half then {
        return q + 1
    }
    if remainder == half then {
        if (q & 1) == 1 then {
            return q + 1
        }
    }
    return q
}

// Converts an IEEE binary64 bit pattern (signed 64-bit integer) to an IEEE
// binary32 bit pattern (nonnegative integer 0..4294967295) with
// round-to-nearest, ties-to-even, canonicalizing NaNs to 0x7FC00000.
function stage1_xrt_binary_internal_f64_bits_to_f32_bits(bits: integer) -> integer {
    let sign = (bits >> 63) & 1
    let exponent64 = (bits >> 52) & STAGE1_XRT_BINARY_F64_EXPONENT_MASK
    let fraction64 = bits & STAGE1_XRT_BINARY_F64_FRACTION_MASK
    if exponent64 == STAGE1_XRT_BINARY_F64_EXPONENT_MASK then {
        if fraction64 != 0 then {
            return STAGE1_XRT_BINARY_F32_CANONICAL_NAN_BITS
        }
        return (sign << 31) | 2139095040
    }
    if exponent64 == 0 and fraction64 == 0 then {
        return sign << 31
    }
    // Normalize the binary64 magnitude into a 53-bit significand `sig` in
    // [2^52, 2^53) and unbiased exponent `exp` such that
    // magnitude = sig * 2^(exp - 52) and magnitude is in [2^exp, 2^(exp+1)).
    let mutable sig = 0
    let mutable exp = 0
    if exponent64 == 0 then {
        // Subnormal binary64: normalize fraction64 left so bit 52 is set.
        let mutable highest = 51
        while highest > 0 and ((fraction64 >> highest) & 1) == 0 {
            highest -= 1
        }
        sig = fraction64 << (52 - highest)
        exp = -1074 + highest
    } else {
        sig = fraction64 | STAGE1_XRT_BINARY_TWO_POW_52
        exp = exponent64 - 1023
    }
    if exp > 127 then {
        return (sign << 31) | 2139095040
    }
    if exp >= -126 then {
        // Normal binary32: keep 24 significand bits (round off 29 bits).
        let mutable rounded = stage1_xrt_binary_internal_round_shift_right(sig, 29)
        let mutable final_exp = exp
        if rounded == 16777216 then {
            rounded = rounded >> 1
            final_exp += 1
            if final_exp > 127 then {
                return (sign << 31) | 2139095040
            }
        }
        let exponent32 = final_exp + 127
        let fraction32 = rounded - 8388608
        return (sign << 31) | (exponent32 << 23) | fraction32
    }
    // Subnormal binary32 (exp in -150..-127) or underflow to signed zero
    // (exp < -150).  The value in units of the smallest binary32 subnormal
    // 2^-149 is sig * 2^(exp - 52 + 149) = sig / 2^(-exp - 97).
    let shift = -exp - 97
    let subnormal = stage1_xrt_binary_internal_round_shift_right(sig, shift)
    if subnormal == 0 then {
        return sign << 31
    }
    if subnormal >= 8388608 then {
        // Rounded up to the smallest normal binary32 (2^-126).
        return (sign << 31) | 8388608
    }
    return (sign << 31) | subnormal
}

// ---------------------------------------------------------------- public API

// Runtime `_runtime_binary_f64_bits_from_double`: returns the signed 64-bit
// IEEE 754 binary64 bit pattern of value.  NaN returns the canonical
// positive quiet NaN 0x7FF8000000000000; +/-0.0 and +/-Inf keep their sign.
function stage1_xrt_binary_binary_f64_bits_from_double(value: float) -> integer {
    if value != value then {
        return STAGE1_XRT_BINARY_F64_CANONICAL_NAN_BITS
    }
    let negative = stage1_xrt_binary_internal_is_negative(value)
    if value == 0.0 then {
        if negative then {
            return STAGE1_XRT_BINARY_F64_SIGN_BIT
        }
        return 0
    }
    if stage1_xrt_binary_internal_is_inf(value) then {
        let magnitude = STAGE1_XRT_BINARY_F64_EXPONENT_MASK << 52
        if negative then {
            return STAGE1_XRT_BINARY_F64_SIGN_BIT + magnitude
        }
        return magnitude
    }
    let mutable magnitude_value = value
    if negative then {
        magnitude_value = -magnitude_value
    }
    // Normalize into [1, 2): value = normalized * 2^k, then
    // mantissa = normalized * 2^52 is an exact integer in [2^52, 2^53).
    let mutable k = 0
    while magnitude_value >= 2.0 {
        magnitude_value = magnitude_value / 2.0
        k += 1
    }
    while magnitude_value < 1.0 {
        magnitude_value = magnitude_value * 2.0
        k -= 1
    }
    let mantissa = (magnitude_value * STAGE1_XRT_BINARY_TWO_POW_52_FLOAT) as integer
    let mutable magnitude = 0
    if k >= -1022 then {
        let biased = k + 1023
        let fraction = mantissa - STAGE1_XRT_BINARY_TWO_POW_52
        magnitude = (biased << 52) | fraction
    } else {
        // Subnormal: value = mantissa * 2^(k - 52); in units of 2^-1074 the
        // fraction is mantissa * 2^(k + 1022) = mantissa >> (-k - 1022).
        let shift = -k - 1022
        magnitude = mantissa >> shift
    }
    if negative then {
        return STAGE1_XRT_BINARY_F64_SIGN_BIT + magnitude
    }
    return magnitude
}

// Runtime `_runtime_binary_f64_from_bits`: reinterprets the signed 64-bit
// integer as an IEEE 754 binary64 bit pattern.  Any NaN bit pattern (quiet or
// signaling, either sign) becomes the canonical NaN value.
function stage1_xrt_binary_binary_f64_from_bits(bits: integer) -> float {
    let negative = bits < 0
    let exponent = (bits >> 52) & STAGE1_XRT_BINARY_F64_EXPONENT_MASK
    let fraction = bits & STAGE1_XRT_BINARY_F64_FRACTION_MASK
    if exponent == STAGE1_XRT_BINARY_F64_EXPONENT_MASK then {
        if fraction != 0 then {
            return stage1_xrt_binary_internal_nan()
        }
        if negative then {
            return stage1_xrt_binary_internal_neg_inf()
        }
        return stage1_xrt_binary_internal_pos_inf()
    }
    if exponent == 0 then {
        if fraction == 0 then {
            let zero = 0.0
            if negative then {
                return -zero
            }
            return zero
        }
        // Subnormal: fraction * 2^-1074 = (fraction * 2^-1022) * 2^-52.
        // Both multiplications are exact because the intermediate is normal
        // and the final value is an exactly representable subnormal.
        let value = ((fraction as float) * STAGE1_XRT_BINARY_MIN_NORMAL) * STAGE1_XRT_BINARY_TWO_POW_MINUS_52
        if negative then {
            return -value
        }
        return value
    }
    let mantissa = 1.0 + (fraction as float) / STAGE1_XRT_BINARY_TWO_POW_52_FLOAT
    let value = mantissa * stage1_xrt_binary_internal_pow2(exponent - 1023)
    if negative then {
        return -value
    }
    return value
}

// Runtime `_runtime_binary_f32_bits_from_double`: rounds value from binary64
// to binary32 (nearest, ties-to-even) and returns the binary32 bit pattern as
// a nonnegative integer in 0..4294967295.  NaN returns 0x7FC00000.
function stage1_xrt_binary_binary_f32_bits_from_double(value: float) -> integer {
    return stage1_xrt_binary_internal_f64_bits_to_f32_bits(
        stage1_xrt_binary_binary_f64_bits_from_double(value))
}

// Runtime `_runtime_binary_f32_from_bits`: masks bits to the low 32 bits
// (runtime casts `(uint32_t)raw`), reinterprets the result as IEEE 754
// binary32, and widens it exactly to binary64.  NaN patterns become the
// canonical NaN value.
function stage1_xrt_binary_binary_f32_from_bits(bits: integer) -> float {
    let raw = bits & 4294967295
    let negative = (raw & STAGE1_XRT_BINARY_F32_SIGN_BIT) != 0
    let exponent = (raw >> 23) & STAGE1_XRT_BINARY_F32_EXPONENT_MASK
    let fraction = raw & STAGE1_XRT_BINARY_F32_FRACTION_MASK
    if exponent == STAGE1_XRT_BINARY_F32_EXPONENT_MASK then {
        if fraction != 0 then {
            return stage1_xrt_binary_internal_nan()
        }
        if negative then {
            return stage1_xrt_binary_internal_neg_inf()
        }
        return stage1_xrt_binary_internal_pos_inf()
    }
    if exponent == 0 then {
        if fraction == 0 then {
            let zero = 0.0
            if negative then {
                return -zero
            }
            return zero
        }
        // Subnormal binary32: fraction * 2^-149 = (fraction * 2^-126) * 2^-23.
        // The value is an exactly representable normal binary64.
        let value = ((fraction as float) * STAGE1_XRT_BINARY_F32_MIN_NORMAL) * STAGE1_XRT_BINARY_TWO_POW_MINUS_23
        if negative then {
            return -value
        }
        return value
    }
    let mantissa = 1.0 + (fraction as float) / 8388608.0
    let value = mantissa * stage1_xrt_binary_internal_pow2(exponent - 127)
    if negative then {
        return -value
    }
    return value
}

// Checked variant of binary_f32_from_bits: rejects bit patterns outside
// 0..4294967295 with a typed error instead of masking/truncating like the
// raw runtime primitive.  Valid patterns behave identically.
function stage1_xrt_binary_binary_f32_from_bits_checked(bits: integer) -> Result<float, Stage1XrtBinaryError> {
    if bits < 0 or bits > 4294967295 then {
        return Result.error(problem: Stage1XrtBinaryError(
            kind: Stage1XrtBinaryErrorKind.bits_out_of_range,
            message: "stage1_xrt_binary: f32_from_bits_checked: bit pattern " + string(bits)
                + " is outside 0..4294967295"))
    }
    return Result.ok(value: stage1_xrt_binary_binary_f32_from_bits(bits))
}

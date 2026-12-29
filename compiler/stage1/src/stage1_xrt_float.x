// X stage1 runtime-core pure-X binary64 text conversion prototype
// (module stage1_xrt_float)
//
// STATUS: WIRED (Round 3, pure-X runtime assembly).  This module is a standalone pure-X companion to
// `compiler/stage1/src/stage1_xrt.x` for a future X-implemented runtime's
// float formatting/parsing surface.  Wired into the pure-X runtime assembly (`stage1_xrt_runtime.x`) and consumed by the Round 3 pure-X XIR interpreter (`stage1_interp.x` / `stage1_xrt_gc_facade.x`); it is only exercised by
// `compiler/stage1/tests/xrt_float_smoke.x`.
//
// Dependency choice (honest):
//   - The module imports only the core stdlib `errors` module for the
//     `Option`/`Result` choice types.  It does NOT import `floattext`,
//     `bigint`, `math`, `bytes`, or any third-party module, and makes no
//     `_runtime_*` calls.  It never uses the runtime's C `snprintf`/`strtod`
//     formatting or parsing primitives, nor the built-in `string(float)`
//     conversion.
//   - All arithmetic is self-contained pure X: IEEE binary64 float operations
//     for classification/helpers and exact integer work for text conversion.
//     Exact formatting uses a small internal base-10^9 big integer (only
//     multiply-by-2/5 needed); exact parsing uses a small internal base-2^30
//     unsigned big integer (multiply, shift, compare, subtract) to compute
//     the correctly rounded binary64 result.  Both are prototype-scale list
//     implementations, not optimized production kernels.
//
// Public API (qualified as stage1_xrt_float.<name>):
//
//   Constants:
//     MAX_DIGITS = 1000                // max fractional/significant digits
//     DEFAULT_SIGNIFICANT_DIGITS = 15  // f64_to_string precision (%.15g)
//     MIN_NORMAL = 2.2250738585072014e-308
//
//   Special-value classification and helpers (all total):
//     f64_is_nan(value) -> boolean
//     f64_is_inf(value) -> boolean               // +inf or -inf
//     f64_is_infinite(value) -> boolean          // alias of f64_is_inf
//     f64_is_finite(value) -> boolean
//     f64_is_negative_zero(value) -> boolean     // true only for -0.0
//     f64_is_negative(value) -> boolean          // sign bit; false for NaN
//     f64_sign(value) -> integer                 // -1, 0, 1 (NaN/zero -> 0)
//     f64_abs(value) -> float                    // NaN -> NaN; -0.0 -> +0.0
//     f64_trunc(value) -> float                  // toward zero; keeps -0.0
//     f64_floor(value) -> float                  // keeps -0.0
//     f64_ceil(value) -> float                   // keeps -0.0
//     f64_round(value) -> float                  // half away from zero
//     f64_classify(value) -> Stage1XrtFloatClass
//
//   Formatting (exact decimal conversion, round half-to-even):
//     f64_format_fixed(value, digits)
//       -> Result<string, Stage1XrtFloatError>   // printf "%.*f", 0..1000
//     f64_format_scientific(value, digits)
//       -> Result<string, Stage1XrtFloatError>   // printf "%.*e", 0..1000
//     f64_format_general(value, significant_digits)
//       -> Result<string, Stage1XrtFloatError>   // %g-style, 1..1000 sig
//     f64_to_string(value) -> string             // total; %.15g-style
//
//   Parsing (strict grammar, exact nearest/tie-to-even rounding):
//     f64_parse(text) -> Result<float, Stage1XrtFloatError>
//
//   Error types:
//     choice Stage1XrtFloatErrorKind {
//       invalid_syntax,   // malformed input; offset is a scalar index
//       out_of_range,     // overflow to inf or underflow to zero; offset -1
//       invalid_digits,   // digit count outside the allowed range; offset -1
//     }
//     record Stage1XrtFloatError {
//       kind: Stage1XrtFloatErrorKind,
//       message: string,  // deterministic, prefixed "stage1_xrt_float: "
//       offset: integer,  // 0..text.length() for syntax errors, else -1
//     }
//
//   Classification choice:
//     choice Stage1XrtFloatClass {
//       nan, positive_infinity, negative_infinity,
//       positive_zero, negative_zero, subnormal, normal,
//     }
//
// Canonical special-value text (matching X runtime `%.15g` where observable):
//   - NaN: "nan".  X canonicalizes every NaN bit pattern to the positive
//     quiet NaN 0x7FF8000000000000 when a float value is created, so the sign
//     of a NaN is not observable in X; this module ignores any NaN sign.
//   - +Inf: "inf"; -Inf: "-inf".
//   - +0.0: "0"; -0.0: "-0" (in f64_to_string / f64_format_general).
//   - Fixed: +0.0 -> "0.00" (digits 2), -0.0 -> "-0.00"; NaN -> "nan",
//     +Inf -> "inf", -Inf -> "-inf" (digits are still validated first, but
//     special values ignore the digit count for the text shape).
//   - Scientific: +0.0 -> "0.00e+00", -0.0 -> "-0.00e+00"; NaN -> "nan",
//     +Inf -> "inf", -Inf -> "-inf".  The exponent always has a sign and at
//     least two digits ("e+00", "e-05", "e+100"), matching C printf and
//     stdlib floattext.
//   - General: +0.0 -> "0", -0.0 -> "-0"; NaN -> "nan", +Inf -> "inf",
//     -Inf -> "-inf".
//
// Formatting semantics:
//   - Every finite binary64 value is decomposed exactly as
//     (-1)^sign * mantissa * 2^exponent (mantissa is an integer < 2^53, also
//     for subnormals after normalization), and the exact finite decimal
//     expansion is built with an internal base-10^9 big integer.  Rounding
//     therefore happens on the exact binary value, not on a rounded decimal
//     approximation: fixed and scientific round half-to-even (ties to even)
//     and match `printf("%.*f")` / `printf("%.*e")` for precision 0..1000 in
//     the default round-to-nearest-even mode (the same rule and exact values
//     as stdlib `floattext.fixed` / `floattext.scientific`).
//   - Examples of exact behavior: fixed(2.5, 0) = "2", fixed(3.5, 0) = "4",
//     fixed(-2.5, 0) = "-2", fixed(0.125, 2) = "0.12", fixed(0.375, 2) =
//     "0.38", fixed(1.005, 2) = "1.00", fixed(2.675, 2) = "2.67",
//     fixed(9.999, 2) = "10.00"; scientific(9.999, 2) = "1.00e+01",
//     scientific(1.7976931348623157e308, 17) = "1.79769313486231571e+308",
//     scientific(5e-324, 5) = "4.94066e-324".
//   - f64_format_general(value, P) formats with P significant digits using the
//     C `%g` style switch: scientific notation when the decimal exponent is
//     < -4 or >= P, fixed notation otherwise, then trailing fractional zeros
//     (and a trailing decimal point) are removed.  P is 1..1000.
//   - f64_to_string(value) is f64_format_general(value, 15): it mirrors the
//     X runtime's `snprintf("%.15g", value)` for finite values (and the
//     canonical specials above).  It is NOT shortest-roundtrip: it always
//     rounds to 15 significant digits.  Values needing 16 or 17 significant
//     digits (for example max binary64 or some irrational-looking literals)
//     will not survive a f64_to_string -> f64_parse round trip.  For a
//     guaranteed binary64 round trip use f64_format_scientific(value, 16)
//     (17 significant digits) or f64_format_general(value, 17); the parser
//     rounds the exact decimal back to the nearest binary64 value.
//   - Digit validation happens before special-value handling: fixed and
//     scientific require 0 <= digits <= 1000, general requires
//     1 <= significant_digits <= 1000; otherwise Result.error with kind
//     invalid_digits.  (This is a deliberate deviation from the C runtime's
//     format_fixed, which clamps digits to 0..1000.)
//   - The output is deterministic and locale-independent: no locale, time,
//     hash-map ordering, or environment input is used.
//
// Parsing semantics:
//   - Grammar (strict; no leading/trailing whitespace, underscores, base
//     prefixes, hex floats, or nan payloads):
//       [+-]? ( digits ['.' digits?] | '.' digits ) ( [eE] [+-]? digits )?
//       [+-]? ( "inf" | "infinity" | "nan" )      // ASCII case-insensitive
//     "inf" and "infinity" return +/- infinity (sign honored); "nan" (with
//     optional sign) returns the canonical NaN and the sign is ignored, as
//     X cannot represent a negative NaN.  Leading zeros are accepted.  At
//     least one digit is required in the significand; an exponent marker, if
//     present, requires at least one exponent digit.  Zero significands
//     return signed zero (preserving "-0") and are checked before range
//     limits, so "0e999999999999999999999" parses as +0.0.
//   - Numeric values are rounded from the exact decimal value to the nearest
//     binary64 value with ties to even, using an internal base-2^30 unsigned
//     big integer.  Input significands longer than 850 significant digits are
//     truncated to 850 digits with a sticky flag for any dropped nonzero
//     digit; 850 is sufficient because the exact decimal expansion of any
//     binary64 rounding midpoint has fewer than 770 significant digits, so
//     the truncation can only matter for exact ties, where the sticky flag
//     selects the correct side.  Explicit decimal exponents are accumulated
//     up to saturation at 10^12 so arbitrarily long exponent digit strings
//     cannot overflow the accumulator; values whose leading decimal exponent
//     is > 308 or < -324 are rejected before big-integer work.
//   - Out-of-range results return Result.error with kind out_of_range:
//       * overflow: rounding carries past the largest finite binary64 value
//         (including any input with leading decimal exponent > 308);
//       * underflow: a subnormal value rounds to zero (including any input
//         with leading decimal exponent < -324).
//     Nonzero subnormal results are accepted, and the smallest subnormal
//     5e-324 is reachable (for example "4.9e-324" and "2.5e-324" parse to
//     5e-324; "2.4e-324" and "1e-324" underflow to zero and return an error).
//     This mirrors stdlib floattext.parse's status-2 rule for underflow to
//     zero and overflow.
//   - Ties-to-even examples: "9007199254740993" (2^53 + 1) parses to
//     9007199254740992, while "9007199254740995" parses to 9007199254740996.
//   - Error kind invalid_syntax carries a deterministic message and an offset
//     equal to the scalar index where parsing failed (0..text.length());
//     out_of_range and invalid_digits use offset -1.  Messages are prefixed
//     "stage1_xrt_float: ".
//
// Honest limitations:
//   - Wired into the pure-X runtime assembly (Round 3); not yet wired into the C runtime, compiler, or stdlib.
//   - No shortest-roundtrip formatting algorithm (Ryu/Grisu/Dragonbox);
//     f64_to_string is fixed at 15 significant digits like the current
//     runtime `%.15g`.  Exact 17-digit round trips are available through
//     f64_format_scientific(value, 16) / f64_format_general(value, 17).
//   - Formatting is exact for every finite binary64 value at every allowed
//     precision (0..1000), but large precisions produce correspondingly large
//     strings (for example fixed(1e308, 1000) is about 1310 characters) and
//     the prototype uses list-backed buffers, so memory exhaustion is not
//     recoverable.
//   - The parser accepts only the grammar above: no whitespace trimming, no
//     hex floats, no underscores, no "nan(payload)" forms, no locale decimal
//     separators.  C `strtod` is more permissive; this module is strict by
//     design.  The runtime `_runtime_parse_float` grammar matches the decimal
//     part but rejects inf/nan; this module additionally accepts the special
//     words (case-insensitive).
//   - NaN sign is ignored (X canonicalizes NaN bit patterns to a positive
//     quiet NaN); a C `snprintf` on a negative NaN could print "-nan" while
//     this module always returns "nan".
//   - Rounding helpers are independent of formatting: f64_round uses half
//     away from zero (matching stdlib math.round), while formatting rounds
//     half-to-even.  f64_trunc/floor/ceil/round only cast floats with
//     |x| < 2^52 to integer (safe range); larger finite values are already
//     integral and are returned unchanged.  f64_abs(NaN) returns NaN.
//   - The exact decimal expansion of binary64 values can have ~800
//     significant digits; formatting builds it explicitly, so it is slower
//     than a table-driven runtime formatter (fine for a prototype and smoke
//     tests, not tuned for throughput).
//   - Parsing a very long digit string still scans the whole string; only
//     the first 850 significant digits plus a sticky bit are used for exact
//     rounding.  Extremely long inputs are bounded only by memory and the
//     exponent saturation rule described above.
//   - Single-threaded; no shared-state mutation between calls.

module stage1_xrt_float

import errors

// ---------------------------------------------------------------- constants

constant STAGE1_XRT_FLOAT_MAX_DIGITS = 1000
constant STAGE1_XRT_FLOAT_DEFAULT_SIGNIFICANT_DIGITS = 15
// Smallest positive normal binary64 value, 2^-1022.
constant STAGE1_XRT_FLOAT_MIN_NORMAL = 2.2250738585072014e-308

// Internal exact-decimal big integer (base 10^9, little-endian limbs).
constant STAGE1_XRT_FLOAT_DECIMAL_BASE = 1000000000

// Internal binary big integer (base 2^30, little-endian limbs).
constant STAGE1_XRT_FLOAT_LIMB_BITS = 30
constant STAGE1_XRT_FLOAT_LIMB_BASE = 1073741824
constant STAGE1_XRT_FLOAT_LIMB_MASK = 1073741823

// Parser limits: keep at most this many significant decimal digits and
// saturate accumulated explicit exponents at this magnitude.
constant STAGE1_XRT_FLOAT_MAX_KEPT_DIGITS = 850
constant STAGE1_XRT_FLOAT_EXP_SATURATION = 1000000000000

// Powers of two used in binary64 decomposition / rounding carry handling.
constant STAGE1_XRT_FLOAT_TWO_POW_52 = 4503599627370496
constant STAGE1_XRT_FLOAT_TWO_POW_53 = 9007199254740992
constant STAGE1_XRT_FLOAT_MAX_BINARY_EXP = 971
constant STAGE1_XRT_FLOAT_MIN_SUBNORMAL_EXP = -1074
constant STAGE1_XRT_FLOAT_MIN_NORMAL_E2 = -1022

// ---------------------------------------------------------------- types

choice Stage1XrtFloatErrorKind {
    invalid_syntax,
    out_of_range,
    invalid_digits,
}

record Stage1XrtFloatError {
    kind: Stage1XrtFloatErrorKind,
    message: string,
    offset: integer,
}

choice Stage1XrtFloatClass {
    nan,
    positive_infinity,
    negative_infinity,
    positive_zero,
    negative_zero,
    subnormal,
    normal,
}

// ---------------------------------------------------------------- errors

function stage1_xrt_float_internal_invalid_syntax_error(message: string, offset: integer) -> Stage1XrtFloatError {
    return Stage1XrtFloatError(
        kind: Stage1XrtFloatErrorKind.invalid_syntax,
        message: "stage1_xrt_float: parse: " + message + " at offset " + string(offset),
        offset: offset)
}

function stage1_xrt_float_internal_overflow_error() -> Stage1XrtFloatError {
    return Stage1XrtFloatError(
        kind: Stage1XrtFloatErrorKind.out_of_range,
        message: "stage1_xrt_float: parse: value overflows binary64",
        offset: -1)
}

function stage1_xrt_float_internal_underflow_error() -> Stage1XrtFloatError {
    return Stage1XrtFloatError(
        kind: Stage1XrtFloatErrorKind.out_of_range,
        message: "stage1_xrt_float: parse: value underflows binary64",
        offset: -1)
}

function stage1_xrt_float_internal_invalid_digits_error(kind: string, digits: integer, minimum: integer) -> Stage1XrtFloatError {
    return Stage1XrtFloatError(
        kind: Stage1XrtFloatErrorKind.invalid_digits,
        message: "stage1_xrt_float: " + kind + " digits " + string(digits)
            + " must be between " + string(minimum) + " and " + string(STAGE1_XRT_FLOAT_MAX_DIGITS),
        offset: -1)
}

// ---------------------------------------------------------------- special values and helpers

function stage1_xrt_float_f64_is_nan(value: float) -> boolean {
    return value != value
}

// True for +Inf and -Inf (false for NaN).
function stage1_xrt_float_f64_is_inf(value: float) -> boolean {
    if value != value then {
        return false
    }
    return value - value != 0.0
}

function stage1_xrt_float_f64_is_infinite(value: float) -> boolean {
    return stage1_xrt_float_f64_is_inf(value)
}

function stage1_xrt_float_f64_is_finite(value: float) -> boolean {
    return not stage1_xrt_float_f64_is_nan(value) and not stage1_xrt_float_f64_is_inf(value)
}

// True only for -0.0 (NaN and +0.0 are false).
function stage1_xrt_float_f64_is_negative_zero(value: float) -> boolean {
    if value != 0.0 then {
        return false
    }
    return 1.0 / value < 0.0
}

// Sign test: false for NaN; true for negative finite values, -Inf, and -0.0.
function stage1_xrt_float_f64_is_negative(value: float) -> boolean {
    if value != value then {
        return false
    }
    if value == 0.0 then {
        return 1.0 / value < 0.0
    }
    return value < 0.0
}

// -1, 0, or 1.  NaN and both zeros return 0 (matching stdlib math.sign).
function stage1_xrt_float_f64_sign(value: float) -> integer {
    if value > 0.0 then {
        return 1
    }
    if value < 0.0 then {
        return -1
    }
    return 0
}

// Absolute value: NaN -> NaN, -0.0 -> +0.0, -Inf -> +Inf.
function stage1_xrt_float_f64_abs(value: float) -> float {
    if value != value then {
        return value
    }
    if value == 0.0 then {
        return 0.0
    }
    if value < 0.0 then {
        return -value
    }
    return value
}

// Truncation toward zero; preserves NaN, infinities, and the sign of zero.
function stage1_xrt_float_f64_trunc(value: float) -> float {
    if value != value then {
        return value
    }
    if value - value != 0.0 then {
        return value
    }
    if value == 0.0 then {
        return value
    }
    let magnitude = stage1_xrt_float_f64_abs(value)
    if magnitude >= 4503599627370496.0 then {
        return value
    }
    let whole = magnitude as integer
    let result = whole as float
    if value < 0.0 then {
        if result == 0.0 then {
            let zero = 0.0
            return -zero
        }
        return -result
    }
    return result
}

function stage1_xrt_float_f64_floor(value: float) -> float {
    if stage1_xrt_float_f64_is_nan(value) or stage1_xrt_float_f64_is_inf(value) or value == 0.0 then {
        return value
    }
    let truncated = stage1_xrt_float_f64_trunc(value)
    if value < 0.0 and truncated != value then {
        return truncated - 1.0
    }
    return truncated
}

function stage1_xrt_float_f64_ceil(value: float) -> float {
    if stage1_xrt_float_f64_is_nan(value) or stage1_xrt_float_f64_is_inf(value) or value == 0.0 then {
        return value
    }
    let truncated = stage1_xrt_float_f64_trunc(value)
    if value > 0.0 and truncated != value then {
        return truncated + 1.0
    }
    return truncated
}

// Round half away from zero (independent of the half-to-even formatting
// rule; matches stdlib math.round).
function stage1_xrt_float_f64_round(value: float) -> float {
    if stage1_xrt_float_f64_is_nan(value) or stage1_xrt_float_f64_is_inf(value) or value == 0.0 then {
        return value
    }
    let truncated = stage1_xrt_float_f64_trunc(value)
    let difference = stage1_xrt_float_f64_abs(value - truncated)
    if difference >= 0.5 then {
        if value > 0.0 then {
            return truncated + 1.0
        }
        return truncated - 1.0
    }
    return truncated
}

// Exact binary64 classification.  Subnormal means finite, nonzero, and
// |value| < MIN_NORMAL.
function stage1_xrt_float_f64_classify(value: float) -> Stage1XrtFloatClass {
    let (kind, negative, mantissa, exponent) = stage1_xrt_float_internal_decompose(value)
    if kind == 3 then {
        return Stage1XrtFloatClass.nan
    }
    if kind == 2 then {
        if negative then {
            return Stage1XrtFloatClass.negative_infinity
        }
        return Stage1XrtFloatClass.positive_infinity
    }
    if kind == 1 then {
        if negative then {
            return Stage1XrtFloatClass.negative_zero
        }
        return Stage1XrtFloatClass.positive_zero
    }
    let magnitude = stage1_xrt_float_f64_abs(value)
    if magnitude < STAGE1_XRT_FLOAT_MIN_NORMAL then {
        return Stage1XrtFloatClass.subnormal
    }
    return Stage1XrtFloatClass.normal
}

// ---------------------------------------------------------------- decomposition

// Decomposes a float into (kind, negative, mantissa, binary_exponent):
//   kind 0: finite nonzero, value = (-1)^negative * mantissa * 2^exponent
//   kind 1: zero (negative records the sign of -0.0)
//   kind 2: infinity (negative records the sign)
//   kind 3: NaN
// For finite nonzero values the magnitude is normalized into [1, 2), so
// mantissa is an exact integer in [2^52, 2^53) and exponent = k - 52.
function stage1_xrt_float_internal_decompose(value: float) -> (integer, boolean, integer, integer) {
    if value != value then {
        return (3, false, 0, 0)
    }
    let difference = value - value
    if difference != 0.0 then {
        if value < 0.0 then {
            return (2, true, 0, 0)
        }
        return (2, false, 0, 0)
    }
    if value == 0.0 then {
        let negative_zero = 1.0 / value < 0.0
        return (1, negative_zero, 0, 0)
    }
    let negative = value < 0.0
    let mutable magnitude = value
    if negative then {
        magnitude = -magnitude
    }
    let mutable k = 0
    while magnitude >= 2.0 {
        magnitude = magnitude / 2.0
        k += 1
    }
    while magnitude < 1.0 {
        magnitude = magnitude * 2.0
        k -= 1
    }
    let scaled = magnitude * 4503599627370496.0
    let mantissa = scaled as integer
    return (0, negative, mantissa, k - 52)
}

// ---------------------------------------------------------------- exact decimal expansion (formatting)

// Builds a base-10^9 little-endian limb list from a nonnegative integer.
function stage1_xrt_float_internal_dec_from_integer(value: integer) -> [integer] {
    let mutable limbs: [integer] = []
    let mutable v = value
    if v == 0 then {
        limbs.push(0)
        return limbs
    }
    while v > 0 {
        limbs.push(v % STAGE1_XRT_FLOAT_DECIMAL_BASE)
        v = v / STAGE1_XRT_FLOAT_DECIMAL_BASE
    }
    return limbs
}

// Multiplies a base-10^9 limb list in place by a small factor (2 or 5).
function stage1_xrt_float_internal_dec_mul_small(mutable a: [integer], factor: integer) -> [integer] {
    let mutable carry = 0
    let mutable i = 0
    while i < a.length() {
        let product = a[i] * factor + carry
        a[i] = product % STAGE1_XRT_FLOAT_DECIMAL_BASE
        carry = product / STAGE1_XRT_FLOAT_DECIMAL_BASE
        i += 1
    }
    while carry > 0 {
        a.push(carry % STAGE1_XRT_FLOAT_DECIMAL_BASE)
        carry = carry / STAGE1_XRT_FLOAT_DECIMAL_BASE
    }
    return a
}

// Converts a base-10^9 limb list to its decimal digit string (no leading
// zeros; lower limbs zero-padded to 9 digits).
function stage1_xrt_float_internal_dec_to_digits(a: [integer]) -> string {
    let count = a.length()
    if count == 0 then {
        return "0"
    }
    let mutable out = new_string_builder()
    out.append_integer(a[count - 1])
    let decimal = "0123456789"
    let mutable i = count - 2
    while i >= 0 {
        let mutable value = a[i]
        let mutable divisor = 100000000
        while divisor > 0 {
            let digit = value / divisor
            out.append_char(decimal[digit])
            value = value % divisor
            divisor = divisor / 10
        }
        i -= 1
    }
    return out.to_string()
}

// Exact decimal expansion of a finite nonzero magnitude:
// returns (digits, q) with |value| = integer(digits) * 10^(-q) exactly and
// digits containing no leading zeros.  Since the value is dyadic, the
// expansion is finite: mantissa * 2^exponent for exponent >= 0, and
// mantissa * 5^(-exponent) * 10^exponent for exponent < 0.
function stage1_xrt_float_internal_exact_expansion(mantissa: integer, exponent: integer) -> (string, integer) {
    let mutable limbs = stage1_xrt_float_internal_dec_from_integer(mantissa)
    if exponent >= 0 then {
        let mutable i = 0
        while i < exponent {
            limbs = stage1_xrt_float_internal_dec_mul_small(limbs, 2)
            i += 1
        }
        return (stage1_xrt_float_internal_dec_to_digits(limbs), 0)
    }
    let q = -exponent
    let mutable j = 0
    while j < q {
        limbs = stage1_xrt_float_internal_dec_mul_small(limbs, 5)
        j += 1
    }
    return (stage1_xrt_float_internal_dec_to_digits(limbs), q)
}

// ---------------------------------------------------------------- decimal digit rounding and layout

// True when every character in text[start..length) is ASCII '0'.
function stage1_xrt_float_internal_all_zeros_from(text: string, start: integer) -> boolean {
    let length = text.length()
    let mutable i = start
    while i < length {
        if (text[i] as integer) != 48 then {
            return false
        }
        i += 1
    }
    return true
}

// Adds one to a nonempty decimal digit string, returning the carried result.
function stage1_xrt_float_internal_increment_digits(text: string) -> string {
    let length = text.length()
    let mutable chars: [character] = []
    let mutable i = 0
    while i < length {
        chars.push(text[i])
        i += 1
    }
    let decimal = "0123456789"
    let mutable carry = true
    i = length - 1
    while i >= 0 and carry {
        let code = chars[i] as integer
        if code == 57 then {
            chars[i] = '0'
        } else {
            chars[i] = decimal[code - 48 + 1]
            carry = false
        }
        i -= 1
    }
    let mutable out = new_string_builder()
    if carry then {
        out.append_char('1')
    }
    i = 0
    while i < length {
        out.append_char(chars[i])
        i += 1
    }
    return out.to_string()
}

// Rounds dig * 10^(-q) to `frac` fractional digits (half-to-even) and returns
// the integer digit string of the rounded magnitude scaled by 10^frac.
function stage1_xrt_float_internal_round_fixed_digits(dig: string, q: integer, frac: integer) -> string {
    let shift = frac - q
    if shift >= 0 then {
        let mutable out = new_string_builder()
        out.append(dig)
        let mutable i = 0
        while i < shift {
            out.append_char('0')
            i += 1
        }
        return out.to_string()
    }
    let cut = -shift
    let length = dig.length()
    if length > cut then {
        let keep = length - cut
        let next_code = dig[keep] as integer
        let mutable round_up = false
        if next_code > 53 then {
            round_up = true
        } else if next_code == 53 then {
            if stage1_xrt_float_internal_all_zeros_from(dig, keep + 1) then {
                let last_code = dig[keep - 1] as integer
                if (last_code - 48) % 2 == 1 then {
                    round_up = true
                }
            } else {
                round_up = true
            }
        }
        let prefix = dig[from 0 until keep]
        if round_up then {
            return stage1_xrt_float_internal_increment_digits(prefix)
        }
        return prefix
    }
    if length == cut then {
        let first = dig[0] as integer
        if first > 53 then {
            return "1"
        }
        if first == 53 then {
            if not stage1_xrt_float_internal_all_zeros_from(dig, 1) then {
                return "1"
            }
        }
    }
    return "0"
}

// Places a decimal point `frac` digits from the right in an integer digit
// string (padding with leading zeros as needed).
function stage1_xrt_float_internal_layout_fixed(rounded: string, frac: integer) -> string {
    if frac == 0 then {
        return rounded
    }
    let length = rounded.length()
    let mutable full_length = length
    if full_length < frac + 1 then {
        full_length = frac + 1
    }
    let pad = full_length - length
    let mutable out = new_string_builder()
    let mutable i = 0
    while i < pad {
        out.append_char('0')
        i += 1
    }
    out.append(rounded)
    let full = out.to_string()
    return full[from 0 until full_length - frac] + "." + full[from full_length - frac until full_length]
}

// Rounds dig * 10^(-q) to `sig` significant digits (half-to-even) and returns
// (mantissa_digits, decimal_exponent) with mantissa_digits.length() == sig.
function stage1_xrt_float_internal_round_scientific_digits(dig: string, q: integer, sig: integer) -> (string, integer) {
    let length = dig.length()
    let exponent = length - 1 - q
    if length <= sig then {
        let mutable out = new_string_builder()
        out.append(dig)
        let mutable i = length
        while i < sig {
            out.append_char('0')
            i += 1
        }
        return (out.to_string(), exponent)
    }
    let next_code = dig[sig] as integer
    let mutable round_up = false
    if next_code > 53 then {
        round_up = true
    } else if next_code == 53 then {
        if stage1_xrt_float_internal_all_zeros_from(dig, sig + 1) then {
            let last_code = dig[sig - 1] as integer
            if (last_code - 48) % 2 == 1 then {
                round_up = true
            }
        } else {
            round_up = true
        }
    }
    if round_up then {
        let incremented = stage1_xrt_float_internal_increment_digits(dig[from 0 until sig])
        if incremented.length() > sig then {
            let mutable out = new_string_builder()
            out.append_char('1')
            let mutable i = 1
            while i < sig {
                out.append_char('0')
                i += 1
            }
            return (out.to_string(), exponent + 1)
        }
        return (incremented, exponent)
    }
    return (dig[from 0 until sig], exponent)
}

// Removes trailing fractional zeros (and a trailing decimal point) from a
// fixed-layout string.  Integer-part zeros are never removed.
function stage1_xrt_float_internal_trim_fixed_fraction(text: string) -> string {
    let length = text.length()
    let mutable dot = -1
    let mutable i = 0
    while i < length and dot < 0 {
        if text[i] == '.' then {
            dot = i
        }
        i += 1
    }
    if dot < 0 then {
        return text
    }
    let mutable end = length
    while end > dot + 1 and text[end - 1] == '0' {
        end -= 1
    }
    if end == dot + 1 then {
        return text[from 0 until dot]
    }
    return text[from 0 until end]
}

// Removes trailing '0' characters from a digit string (used for %g mantissa
// fractional parts).  An all-zero string becomes "".
function stage1_xrt_float_internal_trim_trailing_zeros(text: string) -> string {
    let length = text.length()
    let mutable end = length
    while end > 0 and text[end - 1] == '0' {
        end -= 1
    }
    if end == 0 then {
        return ""
    }
    return text[from 0 until end]
}

// Appends the canonical exponent suffix: 'e', sign, at least two digits.
function stage1_xrt_float_internal_append_exponent(mutable out: StringBuilder, exponent: integer) {
    out.append_char('e')
    let mutable abs_exp = exponent
    if exponent < 0 then {
        out.append_char('-')
        abs_exp = -exponent
    } else {
        out.append_char('+')
    }
    if abs_exp < 10 then {
        out.append_char('0')
    }
    out.append_integer(abs_exp)
    return
}

// ---------------------------------------------------------------- formatting API

function stage1_xrt_float_f64_format_fixed(value: float, digits: integer) -> Result<string, Stage1XrtFloatError> {
    if digits < 0 or digits > STAGE1_XRT_FLOAT_MAX_DIGITS then {
        return Result.error(problem: stage1_xrt_float_internal_invalid_digits_error("fixed", digits, 0))
    }
    let (kind, negative, mantissa, exponent) = stage1_xrt_float_internal_decompose(value)
    if kind == 3 then {
        return Result.ok(value: "nan")
    }
    if kind == 2 then {
        if negative then {
            return Result.ok(value: "-inf")
        }
        return Result.ok(value: "inf")
    }
    if kind == 1 then {
        let body = stage1_xrt_float_internal_layout_fixed("0", digits)
        if negative then {
            return Result.ok(value: "-" + body)
        }
        return Result.ok(value: body)
    }
    let (dig, q) = stage1_xrt_float_internal_exact_expansion(mantissa, exponent)
    let rounded = stage1_xrt_float_internal_round_fixed_digits(dig, q, digits)
    let body = stage1_xrt_float_internal_layout_fixed(rounded, digits)
    if negative then {
        return Result.ok(value: "-" + body)
    }
    return Result.ok(value: body)
}

function stage1_xrt_float_f64_format_scientific(value: float, digits: integer) -> Result<string, Stage1XrtFloatError> {
    if digits < 0 or digits > STAGE1_XRT_FLOAT_MAX_DIGITS then {
        return Result.error(problem: stage1_xrt_float_internal_invalid_digits_error("scientific", digits, 0))
    }
    let (kind, negative, mantissa, exponent) = stage1_xrt_float_internal_decompose(value)
    if kind == 3 then {
        return Result.ok(value: "nan")
    }
    if kind == 2 then {
        if negative then {
            return Result.ok(value: "-inf")
        }
        return Result.ok(value: "inf")
    }
    let sig = digits + 1
    let mutable mantissa_text = "0"
    let mutable decimal_exponent = 0
    if kind == 0 then {
        let (dig, q) = stage1_xrt_float_internal_exact_expansion(mantissa, exponent)
        let (rounded, e) = stage1_xrt_float_internal_round_scientific_digits(dig, q, sig)
        mantissa_text = rounded
        decimal_exponent = e
    } else {
        let mutable out = new_string_builder()
        out.append_char('0')
        let mutable i = 1
        while i < sig {
            out.append_char('0')
            i += 1
        }
        mantissa_text = out.to_string()
    }
    let mutable out = new_string_builder()
    if negative then {
        out.append_char('-')
    }
    out.append_char(mantissa_text[0])
    if sig > 1 then {
        out.append_char('.')
        out.append(mantissa_text[from 1 until sig])
    }
    stage1_xrt_float_internal_append_exponent(out, decimal_exponent)
    return Result.ok(value: out.to_string())
}

// Internal %g-style formatter for a validated significant-digit count.
function stage1_xrt_float_internal_format_general(value: float, significant_digits: integer) -> string {
    let (kind, negative, mantissa, exponent) = stage1_xrt_float_internal_decompose(value)
    if kind == 3 then {
        return "nan"
    }
    if kind == 2 then {
        if negative then {
            return "-inf"
        }
        return "inf"
    }
    if kind == 1 then {
        if negative then {
            return "-0"
        }
        return "0"
    }
    let (dig, q) = stage1_xrt_float_internal_exact_expansion(mantissa, exponent)
    let (rounded, decimal_exponent) = stage1_xrt_float_internal_round_scientific_digits(dig, q, significant_digits)
    let mutable out = new_string_builder()
    if negative then {
        out.append_char('-')
    }
    if decimal_exponent < -4 or decimal_exponent >= significant_digits then {
        out.append_char(rounded[0])
        let mutable fraction = ""
        if significant_digits > 1 then {
            fraction = stage1_xrt_float_internal_trim_trailing_zeros(rounded[from 1 until significant_digits])
        }
        if fraction.length() > 0 then {
            out.append_char('.')
            out.append(fraction)
        }
        stage1_xrt_float_internal_append_exponent(out, decimal_exponent)
    } else {
        let fraction_digits = significant_digits - 1 - decimal_exponent
        let fixed_text = stage1_xrt_float_internal_layout_fixed(rounded, fraction_digits)
        out.append(stage1_xrt_float_internal_trim_fixed_fraction(fixed_text))
    }
    return out.to_string()
}

function stage1_xrt_float_f64_format_general(value: float, significant_digits: integer) -> Result<string, Stage1XrtFloatError> {
    if significant_digits < 1 or significant_digits > STAGE1_XRT_FLOAT_MAX_DIGITS then {
        return Result.error(problem: stage1_xrt_float_internal_invalid_digits_error("general", significant_digits, 1))
    }
    return Result.ok(value: stage1_xrt_float_internal_format_general(value, significant_digits))
}

// Total %.15g-style conversion matching the X runtime's float-to-string
// shape.  Not shortest-roundtrip; see the header note.
function stage1_xrt_float_f64_to_string(value: float) -> string {
    return stage1_xrt_float_internal_format_general(value, STAGE1_XRT_FLOAT_DEFAULT_SIGNIFICANT_DIGITS)
}

// ---------------------------------------------------------------- binary big integer (parsing)

// Multiplies a base-2^30 limb list in place by a small factor (<= 10^9).
function stage1_xrt_float_internal_bu_mul_small(mutable a: [integer], factor: integer) -> [integer] {
    if factor == 0 then {
        a.clear()
        return a
    }
    let mutable carry = 0
    let mutable i = 0
    while i < a.length() {
        let product = a[i] * factor + carry
        a[i] = product & STAGE1_XRT_FLOAT_LIMB_MASK
        carry = product >> STAGE1_XRT_FLOAT_LIMB_BITS
        i += 1
    }
    while carry > 0 {
        a.push(carry & STAGE1_XRT_FLOAT_LIMB_MASK)
        carry = carry >> STAGE1_XRT_FLOAT_LIMB_BITS
    }
    return a
}

// Adds a small nonnegative value (< 2^30) to a base-2^30 limb list in place.
function stage1_xrt_float_internal_bu_add_small(mutable a: [integer], value: integer) -> [integer] {
    let mutable carry = value
    let mutable i = 0
    while carry > 0 and i < a.length() {
        let sum = a[i] + carry
        a[i] = sum & STAGE1_XRT_FLOAT_LIMB_MASK
        carry = sum >> STAGE1_XRT_FLOAT_LIMB_BITS
        i += 1
    }
    if carry > 0 then {
        a.push(carry & STAGE1_XRT_FLOAT_LIMB_MASK)
    }
    return a
}

// Unsigned comparison of normalized base-2^30 limb lists: -1, 0, or 1.
function stage1_xrt_float_internal_bu_compare(a: [integer], b: [integer]) -> integer {
    let a_length = a.length()
    let b_length = b.length()
    if a_length < b_length then {
        return -1
    }
    if a_length > b_length then {
        return 1
    }
    let mutable i = a_length - 1
    while i >= 0 {
        if a[i] < b[i] then {
            return -1
        }
        if a[i] > b[i] then {
            return 1
        }
        i -= 1
    }
    return 0
}

// Returns a new base-2^30 limb list equal to a << bits (bits >= 0).
function stage1_xrt_float_internal_bu_shift_left_bits(a: [integer], bits: integer) -> [integer] {
    let mutable out: [integer] = []
    let count = a.length()
    if count == 0 or bits < 0 then {
        return out
    }
    let limb_shift = bits / STAGE1_XRT_FLOAT_LIMB_BITS
    let bit_shift = bits % STAGE1_XRT_FLOAT_LIMB_BITS
    let mutable i = 0
    while i < limb_shift {
        out.push(0)
        i += 1
    }
    if bit_shift == 0 then {
        i = 0
        while i < count {
            out.push(a[i])
            i += 1
        }
        return out
    }
    let mutable carry = 0
    i = 0
    while i < count {
        let value = a[i]
        let low = (value << bit_shift) & STAGE1_XRT_FLOAT_LIMB_MASK
        let high = value >> (STAGE1_XRT_FLOAT_LIMB_BITS - bit_shift)
        out.push(low | carry)
        carry = high
        i += 1
    }
    if carry != 0 then {
        out.push(carry)
    }
    return out
}

// Subtracts b from a (requires a >= b) and returns the normalized result.
function stage1_xrt_float_internal_bu_sub_in_place(a: [integer], b: [integer]) -> [integer] {
    let mutable result = a
    let b_length = b.length()
    let mutable borrow = 0
    let mutable i = 0
    while i < result.length() {
        let mutable b_value = 0
        if i < b_length then {
            b_value = b[i]
        }
        let mutable difference = result[i] - b_value - borrow
        if difference < 0 then {
            difference += STAGE1_XRT_FLOAT_LIMB_BASE
            borrow = 1
        } else {
            borrow = 0
        }
        result[i] = difference
        i += 1
    }
    while result.length() > 0 and result[result.length() - 1] == 0 {
        result.pop()
    }
    return result
}

// Number of significant bits in a normalized base-2^30 limb list.
function stage1_xrt_float_internal_bu_bit_length(a: [integer]) -> integer {
    let count = a.length()
    if count == 0 then {
        return 0
    }
    let high = a[count - 1]
    let mutable bits = (count - 1) * STAGE1_XRT_FLOAT_LIMB_BITS
    let mutable h = high
    while h > 0 {
        bits += 1
        h = h >> 1
    }
    return bits
}

// Exact floor(log2(num / den)) for positive base-2^30 big integers.
function stage1_xrt_float_internal_bu_floor_log2_ratio(num: [integer], den: [integer]) -> integer {
    let num_bits = stage1_xrt_float_internal_bu_bit_length(num)
    let den_bits = stage1_xrt_float_internal_bu_bit_length(den)
    let mutable e = num_bits - den_bits
    if e >= 0 then {
        let shifted = stage1_xrt_float_internal_bu_shift_left_bits(den, e)
        if stage1_xrt_float_internal_bu_compare(num, shifted) < 0 then {
            e -= 1
        }
    } else {
        let shifted = stage1_xrt_float_internal_bu_shift_left_bits(num, -e)
        if stage1_xrt_float_internal_bu_compare(shifted, den) < 0 then {
            e -= 1
        }
    }
    return e
}

// Multiplies a base-2^30 limb list in place by 10^exponent (exponent >= 0)
// using 10^9 chunks.
function stage1_xrt_float_internal_bu_mul_pow10(mutable a: [integer], exponent: integer) -> [integer] {
    let mutable current = a
    let mutable remaining = exponent
    while remaining >= 9 {
        current = stage1_xrt_float_internal_bu_mul_small(current, 1000000000)
        remaining -= 9
    }
    if remaining > 0 then {
        let mutable factor = 1
        let mutable i = 0
        while i < remaining {
            factor = factor * 10
            i += 1
        }
        current = stage1_xrt_float_internal_bu_mul_small(current, factor)
    }
    return current
}

// Returns 10^exponent as a normalized base-2^30 big integer (exponent >= 0).
function stage1_xrt_float_internal_bu_pow10(exponent: integer) -> [integer] {
    let mutable result: [integer] = []
    result.push(1)
    if exponent <= 0 then {
        return result
    }
    return stage1_xrt_float_internal_bu_mul_pow10(result, exponent)
}

// Parses a nonempty ASCII decimal digit string into a base-2^30 big integer.
function stage1_xrt_float_internal_bu_from_digits(digits: string) -> [integer] {
    let mutable result: [integer] = []
    let length = digits.length()
    let mutable i = 0
    while i < length {
        let digit = (digits[i] as integer) - 48
        result = stage1_xrt_float_internal_bu_mul_small(result, 10)
        result = stage1_xrt_float_internal_bu_add_small(result, digit)
        i += 1
    }
    return result
}

// ---------------------------------------------------------------- parsing helpers

function stage1_xrt_float_internal_is_digit_code(code: integer) -> boolean {
    return code >= 48 and code <= 57
}

function stage1_xrt_float_internal_lower_code(code: integer) -> integer {
    if code >= 65 and code <= 90 then {
        return code + 32
    }
    return code
}

// ASCII case-insensitive match of word at text[pos..].
function stage1_xrt_float_internal_match_word(text: string, pos: integer, word: string) -> boolean {
    let length = text.length()
    let word_length = word.length()
    if pos < 0 or pos + word_length > length then {
        return false
    }
    let mutable i = 0
    while i < word_length {
        let text_code = stage1_xrt_float_internal_lower_code(text[pos + i] as integer)
        let word_code = stage1_xrt_float_internal_lower_code(word[i] as integer)
        if text_code != word_code then {
            return false
        }
        i += 1
    }
    return true
}

function stage1_xrt_float_internal_signed_zero(negative: boolean) -> float {
    let zero = 0.0
    if negative then {
        return -zero
    }
    return zero
}

function stage1_xrt_float_internal_infinity(negative: boolean) -> float {
    let zero = 0.0
    if negative then {
        return -1.0 / zero
    }
    return 1.0 / zero
}

function stage1_xrt_float_internal_nan() -> float {
    let zero = 0.0
    return zero / zero
}

// ---------------------------------------------------------------- parsing API

// Strict decimal/special-word parser with exact nearest/tie-to-even rounding
// to binary64.  See the module header for the grammar, range rules, and
// error semantics.
function stage1_xrt_float_f64_parse(text: string) -> Result<float, Stage1XrtFloatError> {
    let length = text.length()
    if length == 0 then {
        return Result.error(problem: stage1_xrt_float_internal_invalid_syntax_error("empty input", 0))
    }
    let mutable pos = 0
    let mutable negative = false
    let first_code = text[0] as integer
    if first_code == 43 or first_code == 45 then {
        negative = first_code == 45
        pos = 1
    }
    if pos >= length then {
        return Result.error(problem: stage1_xrt_float_internal_invalid_syntax_error("expected digits", pos))
    }
    let start_code = stage1_xrt_float_internal_lower_code(text[pos] as integer)
    if start_code == 105 or start_code == 110 then {
        if stage1_xrt_float_internal_match_word(text, pos, "infinity") then {
            if pos + 8 != length then {
                return Result.error(problem: stage1_xrt_float_internal_invalid_syntax_error("unexpected trailing characters", pos + 8))
            }
            return Result.ok(value: stage1_xrt_float_internal_infinity(negative))
        }
        if stage1_xrt_float_internal_match_word(text, pos, "inf") then {
            if pos + 3 != length then {
                return Result.error(problem: stage1_xrt_float_internal_invalid_syntax_error("unexpected trailing characters", pos + 3))
            }
            return Result.ok(value: stage1_xrt_float_internal_infinity(negative))
        }
        if stage1_xrt_float_internal_match_word(text, pos, "nan") then {
            if pos + 3 != length then {
                return Result.error(problem: stage1_xrt_float_internal_invalid_syntax_error("unexpected trailing characters", pos + 3))
            }
            return Result.ok(value: stage1_xrt_float_internal_nan())
        }
        return Result.error(problem: stage1_xrt_float_internal_invalid_syntax_error("invalid special float word", pos))
    }
    let mutable all_digits = new_string_builder()
    let mutable integer_length = 0
    while pos < length and stage1_xrt_float_internal_is_digit_code(text[pos] as integer) {
        all_digits.append_char(text[pos])
        integer_length += 1
        pos += 1
    }
    let mutable fraction_length = 0
    if pos < length and (text[pos] as integer) == 46 then {
        pos += 1
        while pos < length and stage1_xrt_float_internal_is_digit_code(text[pos] as integer) {
            all_digits.append_char(text[pos])
            fraction_length += 1
            pos += 1
        }
    }
    if integer_length + fraction_length == 0 then {
        return Result.error(problem: stage1_xrt_float_internal_invalid_syntax_error("expected digits", pos))
    }
    let mutable exp_negative = false
    let mutable exp_value = 0
    if pos < length and ((text[pos] as integer) == 101 or (text[pos] as integer) == 69) then {
        pos += 1
        if pos < length and ((text[pos] as integer) == 43 or (text[pos] as integer) == 45) then {
            if (text[pos] as integer) == 45 then {
                exp_negative = true
            }
            pos += 1
        }
        let mutable exp_digits = 0
        while pos < length and stage1_xrt_float_internal_is_digit_code(text[pos] as integer) {
            let digit = (text[pos] as integer) - 48
            if exp_value < STAGE1_XRT_FLOAT_EXP_SATURATION then {
                exp_value = exp_value * 10 + digit
                if exp_value > STAGE1_XRT_FLOAT_EXP_SATURATION then {
                    exp_value = STAGE1_XRT_FLOAT_EXP_SATURATION
                }
            }
            exp_digits += 1
            pos += 1
        }
        if exp_digits == 0 then {
            return Result.error(problem: stage1_xrt_float_internal_invalid_syntax_error("expected exponent digits", pos))
        }
    }
    if pos != length then {
        return Result.error(problem: stage1_xrt_float_internal_invalid_syntax_error("unexpected trailing characters", pos))
    }
    let digits_text = all_digits.to_string()
    let total = digits_text.length()
    let mutable first = -1
    let mutable i = 0
    while i < total and first < 0 {
        if (digits_text[i] as integer) != 48 then {
            first = i
        }
        i += 1
    }
    if first < 0 then {
        return Result.ok(value: stage1_xrt_float_internal_signed_zero(negative))
    }
    let sig_length = total - first
    let mutable exponent_value = exp_value
    if exp_negative then {
        exponent_value = -exp_value
    }
    let leading_exponent = exponent_value - fraction_length + sig_length - 1
    if leading_exponent > 308 then {
        return Result.error(problem: stage1_xrt_float_internal_overflow_error())
    }
    if leading_exponent < -324 then {
        return Result.error(problem: stage1_xrt_float_internal_underflow_error())
    }
    let mutable keep = sig_length
    if keep > STAGE1_XRT_FLOAT_MAX_KEPT_DIGITS then {
        keep = STAGE1_XRT_FLOAT_MAX_KEPT_DIGITS
    }
    let kept = digits_text[from first until first + keep]
    let mutable sticky = false
    let mutable j = first + keep
    while j < total {
        if (digits_text[j] as integer) != 48 then {
            sticky = true
        }
        j += 1
    }
    // Value = int(kept) * 10^e10 + nonnegative dropped tail (< 10^e10).
    let e10 = leading_exponent + 1 - keep
    let mutable num = stage1_xrt_float_internal_bu_from_digits(kept)
    let mutable den: [integer] = []
    den.push(1)
    if e10 >= 0 then {
        num = stage1_xrt_float_internal_bu_mul_pow10(num, e10)
    } else {
        den = stage1_xrt_float_internal_bu_pow10(-e10)
    }
    let e2 = stage1_xrt_float_internal_bu_floor_log2_ratio(num, den)
    let mutable target_exp = e2 - 52
    let mutable is_subnormal = false
    if e2 < STAGE1_XRT_FLOAT_MIN_NORMAL_E2 then {
        target_exp = STAGE1_XRT_FLOAT_MIN_SUBNORMAL_EXP
        is_subnormal = true
    }
    let mutable a = num
    let mutable b = den
    if target_exp >= 0 then {
        b = stage1_xrt_float_internal_bu_shift_left_bits(den, target_exp)
    } else {
        a = stage1_xrt_float_internal_bu_shift_left_bits(num, -target_exp)
    }
    // Binary long division for the 53-bit quotient (54 bits are checked;
    // quotient < 2^53 for normal values and < 2^52 for subnormals).
    let mutable quotient = 0
    let mutable bit = 53
    while bit >= 0 {
        let candidate = stage1_xrt_float_internal_bu_shift_left_bits(b, bit)
        if stage1_xrt_float_internal_bu_compare(a, candidate) >= 0 then {
            a = stage1_xrt_float_internal_bu_sub_in_place(a, candidate)
            quotient = quotient | (1 << bit)
        }
        bit -= 1
    }
    let twice_remainder = stage1_xrt_float_internal_bu_shift_left_bits(a, 1)
    let comparison = stage1_xrt_float_internal_bu_compare(twice_remainder, b)
    let mutable round_up = false
    if comparison > 0 then {
        round_up = true
    } else if comparison == 0 then {
        if sticky then {
            round_up = true
        } else if (quotient % 2) == 1 then {
            round_up = true
        }
    }
    let mutable q_int = quotient
    if round_up then {
        q_int += 1
    }
    let mutable final_exp = target_exp
    if is_subnormal then {
        if q_int == 0 then {
            return Result.error(problem: stage1_xrt_float_internal_underflow_error())
        }
    } else {
        if q_int == STAGE1_XRT_FLOAT_TWO_POW_53 then {
            q_int = STAGE1_XRT_FLOAT_TWO_POW_52
            final_exp += 1
        }
        if final_exp > STAGE1_XRT_FLOAT_MAX_BINARY_EXP then {
            return Result.error(problem: stage1_xrt_float_internal_overflow_error())
        }
    }
    let mutable result = q_int as float
    let mutable step = 0
    if final_exp >= 0 then {
        while step < final_exp {
            result = result * 2.0
            step += 1
        }
    } else {
        while step < -final_exp {
            result = result / 2.0
            step += 1
        }
    }
    if negative then {
        result = -result
    }
    return Result.ok(value: result)
}

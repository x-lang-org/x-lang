// X standard library: exact binary64 decimal conversion (module floattext)
//
// Pure X implementation of the text boundary between IEEE 754 binary64
// values and decimal strings.  The algorithms use exact BigInt arithmetic
// (stdlib/core/math/bigint.x) and plain X float arithmetic, with no runtime
// conversion primitives:
//
//   - floattext.fixed(value, digits)       -> printf "%.*f" formatting
//   - floattext.scientific(value, digits)  -> printf "%.*e" formatting
//   - floattext.parse(text)                -> (status, value) decimal parsing
//
// Formatting rounds half-to-even from the exact binary value of the float.
// Parsing validates the strict decimal grammar ([+-]? (digits ['.' digits?] |
// '.' digits) ([eE] [+-]? digits)?), rounds the exact decimal value to the
// nearest binary64 value with ties to even, and reports status 0 (ok),
// 1 (invalid grammar) or 2 (overflow/underflow to out-of-range).

module floattext

import bigint
import errors

// ---------------------------------------------------------------- decomposition

// Decomposes a float into (kind, negative, mantissa, binary_exponent):
//   kind 0: finite nonzero, value = (-1)^negative * mantissa * 2^exponent
//   kind 1: zero (negative records the sign of -0.0)
//   kind 2: infinity
//   kind 3: NaN
// For finite nonzero values mantissa is the exact 53-bit (or subnormal)
// integer significand and exponent = normalized_binary_exponent - 52.
function floattext_decompose(value: float) -> (integer, boolean, integer, integer) {
    if value != value then {
        return (3, false, 0, 0)
    }
    let diff = value - value
    if diff != 0.0 then {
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

// Exact decimal expansion of a finite nonzero float magnitude:
// returns (digits, q) with |value| = integer(digits) * 10^(-q) exactly,
// digits containing no leading zeros.  Since the value is dyadic this
// expansion is finite: m * 2^e = m * 5^(-e) * 10^e for e < 0.
function floattext_decimal_expansion(value: float) -> (string, integer) {
    let (kind, negative, mantissa, exponent) = floattext_decompose(value)
    if exponent >= 0 then {
        let numerator = bigint.mul(
            bigint.from_integer(mantissa),
            bigint.pow(bigint.from_integer(2), exponent))
        return (bigint.to_string(numerator), 0)
    }
    let q = -exponent
    let numerator = bigint.mul(
        bigint.from_integer(mantissa),
        bigint.pow(bigint.from_integer(5), q))
    return (bigint.to_string(numerator), q)
}

// ------------------------------------------------------------- decimal rounding

function floattext_zeros(count: integer) -> string {
    let mutable out = new_string_builder()
    let mutable i = 0
    while i < count {
        out.append_char('0')
        i += 1
    }
    return out.to_string()
}

// Adds one to a nonempty decimal digit string, returning the carried result.
function floattext_increment_digits(text: string) -> string {
    let length = text.length()
    let decimal = "0123456789"
    let mutable chars: [character] = []
    let mutable i = 0
    while i < length {
        chars.push(text[i])
        i += 1
    }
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

// Rounds dig * 10^(-q) to `frac` fractional digits (half to even) and
// returns the integer digit string of the rounded magnitude scaled by 10^frac.
function floattext_round_fixed_digits(dig: string, q: integer, frac: integer) -> string {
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
            let mutable tail_nonzero = false
            let mutable i = keep + 1
            while i < length {
                if (dig[i] as integer) != 48 then {
                    tail_nonzero = true
                }
                i += 1
            }
            if tail_nonzero then {
                round_up = true
            } else {
                let last_code = dig[keep - 1] as integer
                if (last_code - 48) % 2 == 1 then {
                    round_up = true
                }
            }
        }
        let prefix = dig[from 0 until keep]
        if round_up then {
            return floattext_increment_digits(prefix)
        }
        return prefix
    }
    if length == cut then {
        let first = dig[0] as integer
        if first > 53 then {
            return "1"
        }
        if first == 53 then {
            let mutable tail_nonzero = false
            let mutable i = 1
            while i < length {
                if (dig[i] as integer) != 48 then {
                    tail_nonzero = true
                }
                i += 1
            }
            if tail_nonzero then {
                return "1"
            }
        }
    }
    return "0"
}

// Places a decimal point `frac` digits from the right in an integer digit string.
function floattext_layout_fixed(rounded: string, frac: integer) -> string {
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

// Rounds dig * 10^(-q) to `sig` significant digits (half to even) and
// returns (mantissa_digits, decimal_exponent) with mantissa_digits length sig.
function floattext_round_scientific_digits(dig: string, q: integer, sig: integer) -> (string, integer) {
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
        let mutable tail_nonzero = false
        let mutable i = sig + 1
        while i < length {
            if (dig[i] as integer) != 48 then {
                tail_nonzero = true
            }
            i += 1
        }
        if tail_nonzero then {
            round_up = true
        } else {
            let last_code = dig[sig - 1] as integer
            if (last_code - 48) % 2 == 1 then {
                round_up = true
            }
        }
    }
    if round_up then {
        let incremented = floattext_increment_digits(dig[from 0 until sig])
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

// -------------------------------------------------------------- public format

function floattext_format_fixed_float(value: float, digits: integer) -> string {
    let (kind, negative, mantissa, exponent) = floattext_decompose(value)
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
        let body = floattext_layout_fixed("0", digits)
        if negative then {
            return "-" + body
        }
        return body
    }
    let (dig, q) = floattext_decimal_expansion(value)
    let rounded = floattext_round_fixed_digits(dig, q, digits)
    let body = floattext_layout_fixed(rounded, digits)
    if negative then {
        return "-" + body
    }
    return body
}

function floattext_format_scientific_float(value: float, digits: integer) -> string {
    let (kind, negative, mantissa, exponent) = floattext_decompose(value)
    if kind == 3 then {
        return "nan"
    }
    if kind == 2 then {
        if negative then {
            return "-inf"
        }
        return "inf"
    }
    let sig = digits + 1
    let mutable mantissa_text = "0"
    let mutable decimal_exponent = 0
    if kind == 0 then {
        let (dig, q) = floattext_decimal_expansion(value)
        let (rounded, e) = floattext_round_scientific_digits(dig, q, sig)
        mantissa_text = rounded
        decimal_exponent = e
    } else {
        mantissa_text = "0" + floattext_zeros(sig - 1)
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
    out.append_char('e')
    let mutable abs_exp = decimal_exponent
    if decimal_exponent < 0 then {
        out.append_char('-')
        abs_exp = -decimal_exponent
    } else {
        out.append_char('+')
    }
    if abs_exp < 10 then {
        out.append_char('0')
    }
    out.append_integer(abs_exp)
    return out.to_string()
}

// Generic entry points: integral values are converted to binary64 exactly
// like the historical runtime primitive ((double)integer), other types fail.
function floattext_to_double<T>(value: T) -> float {
    if value is float then {
        return value as float
    }
    if value is integer then {
        return value as float
    }
    errors.panic("format: value must be a number")
    return 0.0
}

function floattext_fixed<T>(value: T, digits: integer) -> string {
    return floattext_format_fixed_float(floattext_to_double(value), digits)
}

function floattext_scientific<T>(value: T, digits: integer) -> string {
    return floattext_format_scientific_float(floattext_to_double(value), digits)
}

// --------------------------------------------------------------------- parsing

function floattext_is_digit(ch: character) -> boolean {
    let code = ch as integer
    return code >= 48 and code <= 57
}

function floattext_compare_pow2(num: BigInt, den: BigInt, k: integer) -> integer {
    if k >= 0 then {
        return bigint.compare(num, bigint.shift_left(den, k))
    }
    return bigint.compare(bigint.shift_left(num, -k), den)
}

function floattext_signed_zero(negative: boolean) -> float {
    let zero = 0.0
    if negative then {
        return -zero
    }
    return zero
}

// Parses a strict decimal float.  Returns (status, value) with status
// 0 = ok, 1 = invalid input, 2 = out of range.
function floattext_parse(text: string) -> (integer, float) {
    let length = text.length()
    let mutable pos = 0
    let mutable negative = false
    if pos < length then {
        let first = text[0]
        if first == '+' then {
            pos = 1
        } else if first == '-' then {
            negative = true
            pos = 1
        }
    }
    let mutable all_digits = new_string_builder()
    let mutable integer_length = 0
    let mutable fraction_length = 0
    while pos < length and floattext_is_digit(text[pos]) {
        all_digits.append_char(text[pos])
        integer_length += 1
        pos += 1
    }
    if pos < length and text[pos] == '.' then {
        pos += 1
        while pos < length and floattext_is_digit(text[pos]) {
            all_digits.append_char(text[pos])
            fraction_length += 1
            pos += 1
        }
    }
    let digit_count = integer_length + fraction_length
    let mutable exp_negative = false
    let mutable exp_value = 0
    if pos < length and (text[pos] == 'e' or text[pos] == 'E') then {
        pos += 1
        if pos < length and (text[pos] == '+' or text[pos] == '-') then {
            if text[pos] == '-' then {
                exp_negative = true
            }
            pos += 1
        }
        let mutable exp_digits = 0
        while pos < length and floattext_is_digit(text[pos]) {
            let code = text[pos] as integer
            if exp_value < 1000000 then {
                exp_value = exp_value * 10 + (code - 48)
                if exp_value > 1000000 then {
                    exp_value = 1000000
                }
            }
            exp_digits += 1
            pos += 1
        }
        if exp_digits == 0 then {
            return (1, 0.0)
        }
    }
    if digit_count == 0 or pos != length then {
        return (1, 0.0)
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
        return (0, floattext_signed_zero(negative))
    }
    let sig_length = total - first
    let mutable exponent_value = exp_value
    if exp_negative then {
        exponent_value = -exp_value
    }
    // Decimal exponent of the leading significant digit.
    let leading_exponent = exponent_value - fraction_length + sig_length - 1
    if leading_exponent > 308 then {
        return (2, 0.0)
    }
    if leading_exponent < -324 then {
        return (2, 0.0)
    }
    let mutable keep = sig_length
    if sig_length > 850 then {
        keep = 850
    }
    let kept = digits_text[from first until first + keep]
    let mutable sticky = false
    if sig_length > keep then {
        let mutable j = first + keep
        while j < total {
            if (digits_text[j] as integer) != 48 then {
                sticky = true
            }
            j += 1
        }
    }
    let dropped = sig_length - keep
    let e10 = exponent_value - fraction_length + dropped
    let mutable num = bigint.parse(kept)
    let mutable den = bigint.from_integer(1)
    if e10 >= 0 then {
        num = bigint.mul(num, bigint.pow(bigint.from_integer(10), e10))
    } else {
        den = bigint.pow(bigint.from_integer(10), -e10)
    }
    // Find the floor of log2(num / den).
    let mutable lo = -1080
    let mutable hi = 1030
    while hi - lo > 1 {
        let mid = (lo + hi) / 2
        if floattext_compare_pow2(num, den, mid) >= 0 then {
            lo = mid
        } else {
            hi = mid
        }
    }
    let e2 = lo
    let mutable target_exp = e2 - 52
    let mutable is_subnormal = false
    if e2 < -1022 then {
        target_exp = -1074
        is_subnormal = true
    }
    let mutable a = num
    let mutable b = den
    if target_exp >= 0 then {
        b = bigint.shift_left(b, target_exp)
    } else {
        a = bigint.shift_left(a, -target_exp)
    }
    let division = bigint.divmod(a, b)
    let quotient = division.quotient
    let remainder = division.remainder
    let twice_remainder = bigint.add(remainder, remainder)
    let cmp = bigint.compare(twice_remainder, b)
    let mutable round_up = false
    if cmp > 0 then {
        round_up = true
    } else if cmp == 0 then {
        if sticky then {
            round_up = true
        } else if bigint.is_odd(quotient) then {
            round_up = true
        }
    }
    let mutable rounded = quotient
    if round_up then {
        rounded = bigint.add(quotient, bigint.from_integer(1))
    }
    let mutable q_int = bigint.to_integer(rounded)
    let mutable final_exp = target_exp
    if is_subnormal then {
        if q_int == 0 then {
            return (2, 0.0)
        }
    } else {
        if q_int == 9007199254740992 then {
            q_int = 4503599627370496
            final_exp += 1
        }
        if final_exp > 971 then {
            return (2, 0.0)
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
    return (0, result)
}

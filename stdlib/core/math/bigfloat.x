// X standard library: arbitrary-precision binary floating point (module bigfloat)
//
// Implements the public API of Go's math/big.Float on top of exact bigint
// rationals (bigrat): precision and rounding-mode fields, signed zero and
// infinities, exact conversions to/from integers, rationals and floats,
// text parsing/formatting, arithmetic, Sqrt, MantExp and accuracy reporting.

module bigfloat

import bigint
import bigrat
import errors
import math
import strings
import bytes

constant BIGFLOAT_ABOVE = 1
constant BIGFLOAT_BELOW = -1
constant BIGFLOAT_EXACT = 0
constant BIGFLOAT_TO_NEAREST_EVEN = 0
constant BIGFLOAT_TO_NEAREST_AWAY = 1
constant BIGFLOAT_TO_ZERO = 2
constant BIGFLOAT_TO_POSITIVE_INF = 3
constant BIGFLOAT_TO_NEGATIVE_INF = 4
constant BIGFLOAT_AWAY_FROM_ZERO = 5
constant BIGFLOAT_MAX_PREC = 4294967295
constant BIGFLOAT_MAX_EXP = 2147483647
constant BIGFLOAT_MIN_EXP = -2147483648
constant BIGFLOAT_MAX_BASE = 62

record BigFloat {
    value: Rat,
    prec: integer,
    mode: integer,
    acc: integer,
    neg_zero: boolean,
    inf: boolean,
    inf_neg: boolean,
}

function bigfloat_binary_exponent(num: BigInt, den: BigInt) -> integer {
    // Returns e with 0.5 <= |num/den| * 2^-e < 1 for nonzero positive num/den.
    let bn = bigint.bit_length(num)
    let bd = bigint.bit_length(den)
    let mutable mut_e = bn - bd
    let mutable ge = false
    if mut_e >= 0 then {
        ge = bigint.compare(num, bigint.shift_left(den, mut_e)) >= 0
    } else {
        ge = bigint.compare(bigint.shift_left(num, -mut_e), den) >= 0
    }
    if ge then { mut_e = mut_e + 1 }
    return mut_e
}

function bigfloat_round_rat(value: Rat, prec: integer, mode: integer) -> (Rat, integer) {
    if bigint.is_zero(value.num) then {
        return (bigrat.new_int64(0), BIGFLOAT_EXACT)
    }
    let mutable p = prec
    if p <= 0 then { p = 53 }
    let negative = bigint.is_negative(value.num)
    let abs_num = bigint.abs(value.num)
    let den = value.den
    let mutable mut_e = bigfloat_binary_exponent(abs_num, den)
    let k = p - mut_e
    let mutable scaled_num = abs_num
    let mutable scaled_den = den
    if k >= 0 then {
        scaled_num = bigint.shift_left(abs_num, k)
    } else {
        scaled_den = bigint.shift_left(den, -k)
    }
    let dm = bigint.divmod(scaled_num, scaled_den)
    let q_floor = dm.quotient
    let rem = dm.remainder
    let twice = bigint.shift_left(rem, 1)
    let half_cmp = bigint.compare(twice, scaled_den)
    let mutable round_up = false
    if bigint.is_zero(rem) then {
        round_up = false
    } else if mode == BIGFLOAT_TO_NEAREST_EVEN then {
        round_up = half_cmp > 0 or (half_cmp == 0 and bigint.is_odd(q_floor))
    } else if mode == BIGFLOAT_TO_NEAREST_AWAY then {
        round_up = half_cmp >= 0
    } else if mode == BIGFLOAT_TO_ZERO then {
        round_up = false
    } else if mode == BIGFLOAT_TO_POSITIVE_INF then {
        round_up = not negative
    } else if mode == BIGFLOAT_TO_NEGATIVE_INF then {
        round_up = negative
    } else if mode == BIGFLOAT_AWAY_FROM_ZERO then {
        round_up = true
    } else {
        round_up = half_cmp > 0 or (half_cmp == 0 and bigint.is_odd(q_floor))
    }
    let mutable q = q_floor
    if round_up then { q = bigint.add(q, bigint.from_integer(1)) }
    let two_p = bigint.shift_left(bigint.from_integer(1), p)
    if bigint.compare(q, two_p) >= 0 then {
        q = bigint.shift_left(bigint.from_integer(1), p - 1)
        mut_e = mut_e + 1
    }
    let shift = mut_e - p
    let mutable rnum = q
    let mut_den = bigint.from_integer(1)
    let mutable rden = mut_den
    if shift >= 0 then {
        rnum = bigint.shift_left(q, shift)
    } else {
        rden = bigint.shift_left(mut_den, -shift)
    }
    if negative then { rnum = bigint.negate(rnum) }
    let rounded = bigrat_new(rnum, rden)
    let cmp = bigrat_cmp(rounded, value)
    let mutable mut_acc = BIGFLOAT_EXACT
    if cmp < 0 then { mut_acc = BIGFLOAT_BELOW }
    else if cmp > 0 then { mut_acc = BIGFLOAT_ABOVE }
    return (rounded, mut_acc)
}

function bigfloat_apply_round(f: BigFloat, value: Rat) -> BigFloat {
    let mutable mut_r = bigfloat_copy(f)
    let (rounded, accuracy) = bigfloat_round_rat(value, mut_r.prec, mut_r.mode)
    mut_r.value = rounded
    mut_r.acc = accuracy
    mut_r.inf = false
    if bigrat_sign(rounded) == 0 then {
        mut_r.neg_zero = f.neg_zero
    } else {
        mut_r.neg_zero = false
    }
    return mut_r
}

function bigfloat_from_rational_rounded(f: BigFloat, value: Rat) -> BigFloat {
    return bigfloat_apply_round(f, value)
}

function bigfloat_new(prec: integer) -> BigFloat {
    let mutable p = prec
    if p == 0 then { p = 53 }
    return BigFloat(value: bigrat.new_int64(0), prec: p, mode: BIGFLOAT_TO_NEAREST_EVEN, acc: BIGFLOAT_EXACT, neg_zero: false, inf: false, inf_neg: false)
}

function bigfloat_accuracy_string(acc: integer) -> string {
    if acc == BIGFLOAT_ABOVE then { return "Above" }
    if acc == BIGFLOAT_BELOW then { return "Below" }
    return "Exact"
}

function bigfloat_rounding_mode_string(mode: integer) -> string {
    if mode == BIGFLOAT_TO_NEAREST_EVEN then { return "ToNearestEven" }
    if mode == BIGFLOAT_TO_NEAREST_AWAY then { return "ToNearestAway" }
    if mode == BIGFLOAT_TO_ZERO then { return "ToZero" }
    if mode == BIGFLOAT_TO_POSITIVE_INF then { return "ToPositiveInf" }
    if mode == BIGFLOAT_TO_NEGATIVE_INF then { return "ToNegativeInf" }
    if mode == BIGFLOAT_AWAY_FROM_ZERO then { return "AwayFromZero" }
    return "Unknown"
}

function bigfloat_err_nan_string(text: string) -> string {
    return "big: " + text
}

function bigfloat_copy(f: BigFloat) -> BigFloat {
    let saved = f.value
    return BigFloat(value: bigrat.set(saved), prec: f.prec, mode: f.mode, acc: f.acc, neg_zero: f.neg_zero, inf: f.inf, inf_neg: f.inf_neg)
}

function bigfloat_set_int64(f: BigFloat, x: integer) -> BigFloat {
    let mutable mut_r = bigfloat_from_rational_rounded(f, bigrat.new_int64(x))
    mut_r.inf = false
    mut_r.neg_zero = false
    return mut_r
}

function bigfloat_set_uint64(f: BigFloat, x: integer) -> BigFloat {
    if x < 0 then {
        let base = bigint.shift_left(bigint.from_integer(1), 64)
        let mag = bigint.add(bigint.from_integer(x), base)
        let mutable mut_r = bigfloat_from_rational_rounded(f, bigrat.new(mag, bigint.from_integer(1)))
        mut_r.inf = false
        mut_r.neg_zero = false
        return mut_r
    }
    return bigfloat_set_int64(f, x)
}

function bigfloat_set_rat(f: BigFloat, r: Rat) -> BigFloat {
    let mutable mut_out = bigfloat_from_rational_rounded(f, bigrat.set(r))
    mut_out.inf = false
    mut_out.neg_zero = false
    return mut_out
}

function bigfloat_set_float64(f: BigFloat, x: float) -> BigFloat {
    if math.is_infinite(x) then {
        return bigfloat_set_inf(f, x < 0.0)
    }
    if math.is_nan(x) then {
        let mutable mut_out = bigfloat_copy(f)
        mut_out.value = bigrat.new_int64(0)
        mut_out.inf = false
        mut_out.acc = BIGFLOAT_EXACT
        mut_out.neg_zero = false
        return mut_out
    }
    let mutable mut_out = bigfloat_from_rational_rounded(f, bigrat.set_float64(x))
    mut_out.inf = false
    mut_out.neg_zero = x == 0.0 and math.is_sign_negative(x)
    return mut_out
}

function bigfloat_set_inf(f: BigFloat, signbit: boolean) -> BigFloat {
    let mutable out = bigfloat_copy(f)
    out.inf = true
    out.inf_neg = signbit
    out.neg_zero = false
    out.value = bigrat.new_int64(0)
    return out
}

function bigfloat_digit_value(ch: character, base: integer) -> integer {
    let code = ch as integer
    if code >= 48 and code <= 57 then {
        let d = code - 48
        if d < base then { return d }
        return -1
    }
    if code >= 97 and code <= 122 then {
        let d = code - 87
        if d < base then { return d }
        return -1
    }
    if code >= 65 and code <= 90 then {
        let d = code - 55
        if d < base then { return d }
        return -1
    }
    return -1
}

function bigfloat_pow_bigint(base: integer, exponent: integer) -> BigInt {
    if exponent < 0 then { return bigint.from_integer(1) }
    if exponent == 0 then { return bigint.from_integer(1) }
    return bigint.pow(bigint.from_integer(base), exponent)
}

// Full Go big.Float.Parse grammar: base 0, 2, 8, 10 or 16; optional sign;
// optional 0b/0o/0x prefix for base 0; underscores for base 0; decimal e/E
// exponent and binary p/P exponent; inf/Inf; entire string must be consumed.
function bigfloat_parse_internal(f: BigFloat, text: string, base_req: integer) -> (BigFloat, integer, boolean) {
    if base_req != 0 and base_req != 2 and base_req != 8 and base_req != 10 and base_req != 16 then {
        errors.panic("bigfloat.Parse: invalid base")
    }
    if text.length() == 0 then {
        return (bigfloat_copy(f), 0, false)
    }
    let mutable pos = 0
    let mutable negative = false
    if text[pos] == '+' or text[pos] == '-' then {
        if text[pos] == '-' then { negative = true }
        pos += 1
    }
    if pos >= text.length() then {
        return (bigfloat_copy(f), 0, false)
    }
    let rest_len = text.length() - pos
    if rest_len == 3 and (text[from pos until text.length()] == "Inf" or text[from pos until text.length()] == "inf") then {
        let out = bigfloat_set_inf(f, negative)
        return (out, 0, true)
    }
    let mutable base = base_req
    if base == 0 then { base = 10 }
    let underscores_ok = base_req == 0
    if base_req == 0 and pos + 1 < text.length() and text[pos] == '0' then {
        let second = text[pos + 1]
        if second == 'b' or second == 'B' then {
            base = 2
            pos += 2
        } else if second == 'o' or second == 'O' then {
            base = 8
            pos += 2
        } else if second == 'x' or second == 'X' then {
            base = 16
            pos += 2
        }
    }
    let mutable mant_int = bigint.from_integer(0)
    let base_big = bigint.from_integer(base)
    let mutable mant_digits = 0
    let mutable frac_digits = 0
    let mutable seen_dot = false
    let mutable prev_digit = false
    let mutable after_prefix = true
    let mutable invalid_sep = false
    let mutable mantissa_done = false
    while pos < text.length() and not mantissa_done {
        let ch = text[pos]
        let dv = bigfloat_digit_value(ch, base)
        if dv >= 0 then {
            mant_int = bigint.add(bigint.mul(mant_int, base_big), bigint.from_integer(dv))
            mant_digits += 1
            if seen_dot then { frac_digits += 1 }
            prev_digit = true
            after_prefix = false
            pos += 1
        } else if ch == '.' and not seen_dot then {
            seen_dot = true
            prev_digit = false
            after_prefix = false
            pos += 1
        } else if ch == '_' and underscores_ok then {
            if not prev_digit and not after_prefix then { invalid_sep = true }
            if pos + 1 >= text.length() or bigfloat_digit_value(text[pos + 1], base) < 0 then {
                invalid_sep = true
            }
            prev_digit = false
            after_prefix = false
            pos += 1
        } else {
            mantissa_done = true
        }
    }
    if mant_digits == 0 then {
        return (bigfloat_copy(f), base, false)
    }
    let mutable exp10 = 0
    let mutable exp2 = 0
    let mutable exp_seen = false
    if pos < text.length() then {
        let echar = text[pos]
        let mutable is_exp = false
        let mutable exp_base = 10
        if echar == 'e' or echar == 'E' then {
            if base != 16 then {
                is_exp = true
                exp_base = 10
            }
        } else if echar == 'p' or echar == 'P' then {
            is_exp = true
            exp_base = 2
        }
        if is_exp then {
            exp_seen = true
            pos += 1
            let mutable eneg = false
            if pos < text.length() and (text[pos] == '+' or text[pos] == '-') then {
                if text[pos] == '-' then { eneg = true }
                pos += 1
            }
            let mutable exp_val = 0
            let mutable exp_digits = 0
            let mutable prev_d = false
            while pos < text.length() {
                let ch = text[pos]
                if ch >= '0' and ch <= '9' then {
                    exp_val = exp_val * 10 + ((ch as integer) - 48)
                    exp_digits += 1
                    prev_d = true
                    pos += 1
                } else if ch == '_' and underscores_ok then {
                    if not prev_d then { invalid_sep = true }
                    if pos + 1 >= text.length() or text[pos + 1] < '0' or text[pos + 1] > '9' then {
                        invalid_sep = true
                    }
                    prev_d = false
                    pos += 1
                } else {
                    break
                }
            }
            if exp_digits == 0 then {
                return (bigfloat_copy(f), base, false)
            }
            if eneg then { exp_val = -exp_val }
            if exp_base == 10 then { exp10 = exp_val } else { exp2 = exp_val }
        }
    }
    if pos != text.length() or invalid_sep then {
        return (bigfloat_copy(f), base, false)
    }
    // Convert the mantissa and exponents into an exact rational.
    if base == 10 then {
        exp10 = exp10 - frac_digits
    } else {
        let bits_per = 1
        let mutable bpd = 1
        if base == 8 then { bpd = 3 } else if base == 16 then { bpd = 4 }
        exp2 = exp2 - frac_digits * bpd
    }
    let mutable num = mant_int
    let mutable den = bigint.from_integer(1)
    if exp10 > 0 then {
        num = bigint.mul(num, bigfloat_pow_bigint(10, exp10))
    } else if exp10 < 0 then {
        den = bigint.mul(den, bigfloat_pow_bigint(10, -exp10))
    }
    if exp2 > 0 then {
        num = bigint.shift_left(num, exp2)
    } else if exp2 < 0 then {
        den = bigint.shift_left(den, -exp2)
    }
    if negative then { num = bigint.negate(num) }
    if bigint.is_zero(num) then {
        let mutable mut_out = bigfloat_copy(f)
        mut_out.value = bigrat.new_int64(0)
        mut_out.inf = false
        mut_out.acc = BIGFLOAT_EXACT
        mut_out.neg_zero = negative
        return (mut_out, base, true)
    }
    let exact = bigrat_new(num, den)
    let mutable mut_out = bigfloat_apply_round(f, exact)
    mut_out.inf = false
    mut_out.neg_zero = false
    return (mut_out, base, true)
}

function bigfloat_set_string(f: BigFloat, text: string) -> (BigFloat, boolean) {
    let (out, used_base, ok) = bigfloat_parse_internal(f, text, 0)
    return (out, ok)
}

function bigfloat_parse(f: BigFloat, text: string, base: integer) -> (BigFloat, integer, boolean) {
    return bigfloat_parse_internal(f, text, base)
}

function bigfloat_sign(f: BigFloat) -> integer {
    if f.inf then {
        if f.inf_neg then { return -1 }
        return 1
    }
    return bigrat.sign(f.value)
}

function bigfloat_signbit(f: BigFloat) -> boolean {
    if f.inf then { return f.inf_neg }
    if bigrat.sign(f.value) == 0 then { return f.neg_zero }
    return bigrat.sign(f.value) < 0
}

function bigfloat_is_inf(f: BigFloat) -> boolean {
    return f.inf
}

function bigfloat_is_int(f: BigFloat) -> boolean {
    if f.inf then { return false }
    return bigrat.is_int(f.value)
}

function bigfloat_neg(f: BigFloat) -> BigFloat {
    let mutable r = bigfloat_copy(f)
    if r.inf then {
        r.inf_neg = not r.inf_neg
    } else {
        let s = bigrat.sign(r.value)
        if s == 0 then {
            r.neg_zero = not r.neg_zero
        } else {
            r.value = bigrat.neg(r.value)
        }
    }
    return r
}

function bigfloat_abs(f: BigFloat) -> BigFloat {
    let mutable r = bigfloat_copy(f)
    if r.inf then { r.inf_neg = false }
    else {
        r.value = bigrat.abs(r.value)
        r.neg_zero = false
    }
    return r
}

function bigfloat_cmp(a: BigFloat, b: BigFloat) -> integer {
    if a.inf or b.inf then {
        if a.inf and b.inf then {
            if a.inf_neg == b.inf_neg then { return 0 }
            if a.inf_neg then { return -1 }
            return 1
        }
        if a.inf then {
            if a.inf_neg then { return -1 }
            return 1
        }
        if b.inf_neg then { return 1 }
        return -1
    }
    return bigrat.cmp(a.value, b.value)
}

function bigfloat_add_impl(a: BigFloat, b: BigFloat) -> BigFloat {
    let mutable r = bigfloat_copy(a)
    if a.inf or b.inf then {
        if a.inf and b.inf then {
            if a.inf_neg == b.inf_neg then {
                r.inf = true
                r.inf_neg = a.inf_neg
                return r
            }
            errors.panic("bigfloat: addition of infinities with opposite signs")
        }
        if a.inf then { return bigfloat_copy(a) }
        return bigfloat_copy(b)
    }
    let exact_sum = bigrat.add(a.value, b.value)
    let (rounded, accuracy) = bigfloat_round_rat(exact_sum, a.prec, a.mode)
    r.value = rounded
    r.acc = accuracy
    r.neg_zero = bigrat.sign(rounded) == 0 and a.neg_zero and b.neg_zero
    r.inf = false
    return r
}

function bigfloat_add(a: BigFloat, b: BigFloat) -> BigFloat {
    return bigfloat_add_impl(a, b)
}

function bigfloat_sub(a: BigFloat, b: BigFloat) -> BigFloat {
    return bigfloat_add_impl(a, bigfloat_neg(b))
}

function bigfloat_mul(a: BigFloat, b: BigFloat) -> BigFloat {
    let mutable r = bigfloat_copy(a)
    if a.inf or b.inf then {
        let sa = bigfloat_sign(a)
        let sb = bigfloat_sign(b)
        if sa == 0 or sb == 0 then {
            errors.panic("bigfloat: multiplication of infinity by zero")
        }
        r.inf = true
        r.inf_neg = (sa < 0) != (sb < 0)
        r.neg_zero = false
        return r
    }
    let exact_product = bigrat.mul(a.value, b.value)
    let (rounded, accuracy) = bigfloat_round_rat(exact_product, a.prec, a.mode)
    r.value = rounded
    r.acc = accuracy
    r.inf = false
    if bigrat.sign(rounded) == 0 then {
        r.neg_zero = bigfloat_signbit(a) != bigfloat_signbit(b)
    } else {
        r.neg_zero = false
    }
    return r
}

function bigfloat_quo(a: BigFloat, b: BigFloat) -> BigFloat {
    let mutable r = bigfloat_copy(a)
    if a.inf or b.inf then {
        if a.inf and b.inf then {
            errors.panic("bigfloat: division of infinity by infinity")
        }
        if a.inf then {
            r.inf = true
            let sa = bigfloat_sign(a)
            let sb = bigfloat_sign(b)
            r.inf_neg = (sa < 0) != (sb < 0)
            r.neg_zero = false
            return r
        }
        // finite / inf = signed zero
        r.inf = false
        r.value = bigrat.new_int64(0)
        r.neg_zero = bigfloat_signbit(a) != bigfloat_signbit(b)
        return r
    }
    if bigrat.sign(b.value) == 0 then {
        errors.panic("bigfloat: division by zero")
    }
    let exact_quotient = bigrat.quo(a.value, b.value)
    let (rounded, accuracy) = bigfloat_round_rat(exact_quotient, a.prec, a.mode)
    r.value = rounded
    r.acc = accuracy
    r.inf = false
    if bigrat.sign(rounded) == 0 then {
        r.neg_zero = bigfloat_signbit(a) != bigfloat_signbit(b)
    } else {
        r.neg_zero = false
    }
    return r
}

function bigfloat_prec(f: BigFloat) -> integer {
    return f.prec
}

function bigfloat_min_prec(f: BigFloat) -> integer {
    if f.inf then { return 0 }
    if bigrat.sign(f.value) == 0 then { return 0 }
    return bigint.bit_length(bigrat.num(f.value))
}

function bigfloat_set_prec(f: BigFloat, prec: integer) -> BigFloat {
    let mutable r = bigfloat_copy(f)
    let mutable p = prec
    if p == 0 then { p = 53 }
    r.prec = p
    if not r.inf then {
        let (rounded, accuracy) = bigfloat_round_rat(r.value, r.prec, r.mode)
        r.value = rounded
        r.acc = accuracy
    }
    return r
}

function bigfloat_mode(f: BigFloat) -> integer {
    return f.mode
}

function bigfloat_set_mode(f: BigFloat, mode: integer) -> BigFloat {
    let mutable r = bigfloat_copy(f)
    r.mode = mode
    return r
}

function bigfloat_acc(f: BigFloat) -> integer {
    return f.acc
}

function bigfloat_float64(f: BigFloat) -> (float, integer) {
    if f.inf then {
        if f.inf_neg then { return (-1.0 / 0.0, BIGFLOAT_EXACT) }
        return (1.0 / 0.0, BIGFLOAT_EXACT)
    }
    if bigrat_sign(f.value) == 0 then {
        if f.neg_zero then { return (0.0 * -1.0, BIGFLOAT_EXACT) }
        return (0.0, BIGFLOAT_EXACT)
    }
    let (rounded, _acc) = bigfloat_round_rat(f.value, 53, BIGFLOAT_TO_NEAREST_EVEN)
    let abs_num = bigint.abs(rounded.num)
    let den = rounded.den
    let e = bigfloat_binary_exponent(abs_num, den)
    let scale = 53 - e
    let mutable q = bigint.from_integer(0)
    if scale >= 0 then {
        q = bigint.div(bigint.shift_left(abs_num, scale), den)
    } else {
        q = bigint.div(abs_num, bigint.shift_left(den, -scale))
    }
    let qf = bigint.float64(q)
    let mutable result = math.ldexp(qf, e - 53)
    if rounded.num.negative then { result = -result }
    if math.is_infinite(result) then {
        if rounded.num.negative then { return (-1.0 / 0.0, BIGFLOAT_BELOW) }
        return (1.0 / 0.0, BIGFLOAT_ABOVE)
    }
    if result == 0.0 then {
        if rounded.num.negative then { return (0.0 * -1.0, BIGFLOAT_ABOVE) }
        return (0.0, BIGFLOAT_BELOW)
    }
    let exact_float_rat = bigrat.set_float64(result)
    let cmp = bigrat_cmp(exact_float_rat, f.value)
    if cmp == 0 then { return (result, BIGFLOAT_EXACT) }
    if cmp < 0 then { return (result, BIGFLOAT_BELOW) }
    return (result, BIGFLOAT_ABOVE)
}

function bigfloat_float32(f: BigFloat) -> (float, integer) {
    if f.inf then {
        if f.inf_neg then { return (-1.0 / 0.0, BIGFLOAT_EXACT) }
        return (1.0 / 0.0, BIGFLOAT_EXACT)
    }
    if bigrat_sign(f.value) == 0 then {
        if f.neg_zero then { return (0.0 * -1.0, BIGFLOAT_EXACT) }
        return (0.0, BIGFLOAT_EXACT)
    }
    let (rounded, _acc) = bigfloat_round_rat(f.value, 24, BIGFLOAT_TO_NEAREST_EVEN)
    let abs_num = bigint.abs(rounded.num)
    let den = rounded.den
    let e = bigfloat_binary_exponent(abs_num, den)
    let scale = 24 - e
    let mutable q = bigint.from_integer(0)
    if scale >= 0 then {
        q = bigint.div(bigint.shift_left(abs_num, scale), den)
    } else {
        q = bigint.div(abs_num, bigint.shift_left(den, -scale))
    }
    let qf = bigint.float64(q)
    let mutable result = math.ldexp(qf, e - 23)
    if rounded.num.negative then { result = -result }
    result = math.f32_from_bits(math.f32_bits_from_float(result))
    if math.is_infinite(result) then {
        if rounded.num.negative then { return (-1.0 / 0.0, BIGFLOAT_BELOW) }
        return (1.0 / 0.0, BIGFLOAT_ABOVE)
    }
    if result == 0.0 then {
        if rounded.num.negative then { return (0.0 * -1.0, BIGFLOAT_ABOVE) }
        return (0.0, BIGFLOAT_BELOW)
    }
    let exact_float_rat = bigrat.set_float64(result)
    let cmp = bigrat_cmp(exact_float_rat, f.value)
    if cmp == 0 then { return (result, BIGFLOAT_EXACT) }
    if cmp < 0 then { return (result, BIGFLOAT_BELOW) }
    return (result, BIGFLOAT_ABOVE)
}

function bigfloat_rat(f: BigFloat) -> (Rat, integer) {
    if f.inf then {
        errors.panic("bigfloat: cannot convert infinity to Rat")
    }
    return (bigrat.set(f.value), BIGFLOAT_EXACT)
}

function bigfloat_int(f: BigFloat) -> (BigInt, integer) {
    if f.inf then {
        errors.panic("bigfloat: cannot convert infinity to Int")
    }
    let q = bigint.div(bigrat.num(f.value), bigrat.denom(f.value))
    return (q, BIGFLOAT_EXACT)
}

function bigfloat_int64(f: BigFloat) -> (integer, integer) {
    if f.inf then {
        errors.panic("bigfloat: cannot convert infinity to Int64")
    }
    let q = bigint.div(bigrat.num(f.value), bigrat.denom(f.value))
    return (bigint.to_integer(q), BIGFLOAT_EXACT)
}

function bigfloat_uint64(f: BigFloat) -> (integer, integer) {
    if f.inf then {
        errors.panic("bigfloat: cannot convert infinity to Uint64")
    }
    let q = bigint.div(bigrat.num(f.value), bigrat.denom(f.value))
    return (bigint.to_integer(q), BIGFLOAT_EXACT)
}

// bigfloat_mant_exp returns (m, exp) with f = m * 2^exp and 0.5 <= |m| < 1
// for finite non-zero f; zero and infinity return exp 0 without rescaling.
function bigfloat_mant_exp(f: BigFloat) -> (BigFloat, integer) {
    let mutable r = bigfloat_copy(f)
    if f.inf then { return (r, 0) }
    let s = bigrat.sign(f.value)
    if s == 0 then { return (r, 0) }
    let signed_num = bigrat.num(f.value)
    let abs_num = bigint.abs(signed_num)
    let den = bigrat.denom(f.value)
    let bn = bigint.bit_length(abs_num)
    let bd = bigint.bit_length(den)
    let mutable exp = bn - bd
    let one = bigint.from_integer(1)
    let mutable ge_one = false
    if exp >= 0 then {
        ge_one = bigint.compare(abs_num, bigint.shift_left(den, exp)) >= 0
    } else {
        ge_one = bigint.compare(bigint.shift_left(abs_num, -exp), den) >= 0
    }
    if ge_one then { exp = exp + 1 }
    if exp >= 0 then {
        r.value = bigrat.new(signed_num, bigint.shift_left(den, exp))
    } else {
        r.value = bigrat.new(bigint.shift_left(signed_num, -exp), den)
    }
    return (r, exp)
}

// bigfloat_set_mant_exp scales f by 2^exp, inverse of bigfloat_mant_exp.
function bigfloat_set_mant_exp(f: BigFloat, exp: integer) -> BigFloat {
    let mutable r = bigfloat_copy(f)
    if f.inf then { return r }
    if bigrat.sign(f.value) == 0 then { return r }
    let num = bigrat.num(f.value)
    let den = bigrat.denom(f.value)
    if exp >= 0 then {
        r.value = bigrat.new(bigint.shift_left(num, exp), den)
    } else {
        r.value = bigrat.new(num, bigint.shift_left(den, -exp))
    }
    return r
}

function bigfloat_sqrt(f: BigFloat) -> BigFloat {
    let mutable r = bigfloat_copy(f)
    if f.inf then {
        if f.inf_neg then { errors.panic("bigfloat: square root of negative number") }
        r.acc = BIGFLOAT_EXACT
        return r
    }
    if bigfloat_sign(f) < 0 then {
        errors.panic("bigfloat: square root of negative number")
    }
    // sqrt(num/den) is computed at p fractional binary bits as
    // floor(sqrt(num * 2^(2p) / den)), then rounded according to f.mode.
    let p = f.prec
    if bigrat.sign(f.value) == 0 then {
        r.value = bigrat.new_int64(0)
        r.acc = BIGFLOAT_EXACT
        return r
    }
    let one = bigint.from_integer(1)
    let num = bigrat.num(f.value)
    let den = bigrat.denom(f.value)
    let scaled_den = bigint.shift_left(one, p)
    let scale = bigint.shift_left(one, 2 * p)
    let scaled_num = bigint.mul(num, scale)
    let q = bigint.sqrt(bigint.div(scaled_num, den))
    let q2 = bigint.mul(q, q)
    let exact = bigint.compare(bigint.mul(q2, den), scaled_num) == 0
    let mutable qf = q
    let mutable acc = BIGFLOAT_EXACT
    if not exact then {
        // Compare sqrt(scaled_num/den) with q + 1/2 by squaring:
        // 4*scaled_num versus den*(2q+1)^2.
        let lhs = bigint.mul(bigint.from_integer(4), scaled_num)
        let two_q_plus_one = bigint.add(bigint.mul(bigint.from_integer(2), q), one)
        let rhs = bigint.mul(den, bigint.mul(two_q_plus_one, two_q_plus_one))
        let half_cmp = bigint.compare(lhs, rhs)
        let mutable round_up = false
        if f.mode == BIGFLOAT_TO_NEAREST_EVEN then {
            round_up = half_cmp > 0 or (half_cmp == 0 and bigint.is_odd(q))
        } else if f.mode == BIGFLOAT_TO_NEAREST_AWAY then {
            round_up = half_cmp >= 0
        } else if f.mode == BIGFLOAT_TO_ZERO then {
            round_up = false
        } else if f.mode == BIGFLOAT_TO_POSITIVE_INF then {
            round_up = true
        } else if f.mode == BIGFLOAT_TO_NEGATIVE_INF then {
            round_up = false
        } else if f.mode == BIGFLOAT_AWAY_FROM_ZERO then {
            round_up = true
        } else {
            round_up = half_cmp > 0 or (half_cmp == 0 and bigint.is_odd(q))
        }
        if round_up then {
            qf = bigint.add(q, one)
            acc = BIGFLOAT_ABOVE
        } else {
            acc = BIGFLOAT_BELOW
        }
    }
    r.value = bigrat.new(qf, scaled_den)
    r.acc = acc
    r.neg_zero = false
    return r
}

function bigfloat_pow10(exp: integer) -> BigInt {
    if exp < 0 then { return bigint.from_integer(1) }
    return bigint.pow(bigint.from_integer(10), exp)
}

function bigfloat_compare_pow10(num_abs: BigInt, den: BigInt, k: integer) -> integer {
    if k >= 0 then {
        let p10 = bigfloat_pow10(k)
        return bigint.compare(num_abs, bigint.mul(den, p10))
    }
    let p10 = bigfloat_pow10(-k)
    return bigint.compare(bigint.mul(num_abs, p10), den)
}

function bigfloat_decimal_exp(num_abs: BigInt, den: BigInt) -> integer {
    let bn = bigint.bit_length(num_abs)
    let bd = bigint.bit_length(den)
    let approx = math.floor(((bn - bd) as float) * 0.3010299956639812) as integer + 1
    let mutable exp = approx
    let mutable guard = 0
    while bigfloat_compare_pow10(num_abs, den, exp - 1) < 0 and guard < 10000 {
        exp -= 1
        guard += 1
    }
    guard = 0
    while bigfloat_compare_pow10(num_abs, den, exp) >= 0 and guard < 10000 {
        exp += 1
        guard += 1
    }
    return exp
}

function bigfloat_parse_decimal_digits(text: string) -> BigInt {
    let ten = bigint.from_integer(10)
    let mutable value = bigint.from_integer(0)
    let mutable i = 0
    while i < text.length() {
        let digit = (text[i] as integer) - 48
        value = bigint.add(bigint.mul(value, ten), bigint.from_integer(digit))
        i += 1
    }
    return value
}

// Returns n significant decimal digits (as a string of length n) and the
// decimal exponent exp with value ~= 0.<digits> * 10^exp, rounded to nearest
// even at the last digit.
function bigfloat_decimal_digits(num_abs: BigInt, den: BigInt, n: integer, exp_in: integer) -> (string, integer) {
    let mutable exp = exp_in
    let shift = n - exp
    let mutable sn = num_abs
    let mutable sd = den
    if shift >= 0 then {
        sn = bigint.mul(num_abs, bigfloat_pow10(shift))
    } else {
        sd = bigint.mul(den, bigfloat_pow10(-shift))
    }
    let dm = bigint.divmod(sn, sd)
    let mutable q = dm.quotient
    let rem = dm.remainder
    let twice = bigint.shift_left(rem, 1)
    let cmp = bigint.compare(twice, sd)
    if cmp > 0 or (cmp == 0 and bigint.is_odd(q)) then {
        q = bigint.add(q, bigint.from_integer(1))
    }
    let mut_text = bigint.to_string(q)
    let mutable text = mut_text
    if text.length() > n then {
        text = text[from 0 until n]
        exp += 1
    }
    while text.length() < n {
        text = "0" + text
    }
    return (text, exp)
}

function bigfloat_trim_decimal_zeros(digits: string) -> string {
    let mutable end = digits.length()
    while end > 1 and digits[end - 1] == '0' {
        end -= 1
    }
    return digits[from 0 until end]
}

function bigfloat_decimal_matches(f: BigFloat, digits: string, exp: integer) -> boolean {
    let int_val = bigfloat_parse_decimal_digits(digits)
    let shift = exp - digits.length()
    let mutable candidate = bigrat.new_int64(0)
    if shift >= 0 then {
        candidate = bigrat.new(bigint.mul(int_val, bigfloat_pow10(shift)), bigint.from_integer(1))
    } else {
        candidate = bigrat.new(int_val, bigfloat_pow10(-shift))
    }
    let (rounded, accuracy) = bigfloat_round_rat(candidate, f.prec, BIGFLOAT_TO_NEAREST_EVEN)
    return bigrat_cmp(rounded, bigrat_abs(f.value)) == 0
}

function bigfloat_shortest_digits(f: BigFloat) -> (string, integer) {
    let abs_num = bigint.abs(bigrat.num(f.value))
    let den = bigrat.denom(f.value)
    let exp0 = bigfloat_decimal_exp(abs_num, den)
    let mutable mut_max = math.ceil((f.prec as float) * 0.3010299956639812) as integer + 2
    if mut_max < 2 then { mut_max = 2 }
    if mut_max > 60 then { mut_max = 60 }
    let mutable n = 1
    let mutable found = false
    let mutable out_digits = ""
    let mutable out_exp = exp0
    while n <= mut_max and not found {
        let (digits, exp) = bigfloat_decimal_digits(abs_num, den, n, exp0)
        if bigfloat_decimal_matches(f, digits, exp) then {
            out_digits = digits
            out_exp = exp
            found = true
        } else {
            n += 1
        }
    }
    if not found then {
        let (digits, exp) = bigfloat_decimal_digits(abs_num, den, mut_max, exp0)
        out_digits = digits
        out_exp = exp
    }
    return (out_digits, out_exp)
}

function bigfloat_format_fixed_from_digits(digits: string, exp: integer, frac_digits: integer) -> string {
    let mutable out = new_string_builder()
    if exp > 0 then {
        let mutable m = digits.length()
        if m > exp then { m = exp }
        let mutable i = 0
        while i < m {
            out.append_char(digits[i])
            i += 1
        }
        while i < exp {
            out.append_char('0')
            i += 1
        }
    } else {
        out.append_char('0')
    }
    if frac_digits > 0 then {
        out.append_char('.')
        let mutable k = 0
        while k < frac_digits {
            let idx = exp + k
            if idx >= 0 and idx < digits.length() then {
                out.append_char(digits[idx])
            } else {
                out.append_char('0')
            }
            k += 1
        }
    }
    return out.to_string()
}

function bigfloat_format_exp_from_digits(digits: string, exp: integer, prec: integer, exp_char: character) -> string {
    let mutable out = new_string_builder()
    if digits.length() > 0 then {
        out.append_char(digits[0])
    } else {
        out.append_char('0')
    }
    if prec > 0 then {
        out.append_char('.')
        let mutable i = 1
        while i <= prec {
            if i < digits.length() then {
                out.append_char(digits[i])
            } else {
                out.append_char('0')
            }
            i += 1
        }
    }
    out.append_char(exp_char)
    let exp10 = exp - 1
    let mutable magnitude = exp10
    if magnitude < 0 then {
        out.append_char('-')
        magnitude = -magnitude
    } else {
        out.append_char('+')
    }
    if magnitude < 10 then { out.append_char('0') }
    let exp_text = string(magnitude)
    let mutable k = 0
    while k < exp_text.length() {
        out.append_char(exp_text[k])
        k += 1
    }
    return out.to_string()
}

function bigfloat_fixed_scaled_round(f: BigFloat, prec: integer) -> string {
    let abs_num = bigint.abs(bigrat.num(f.value))
    let den = bigrat.denom(f.value)
    let sn = bigint.mul(abs_num, bigfloat_pow10(prec))
    let dm = bigint.divmod(sn, den)
    let mutable q = dm.quotient
    let rem = dm.remainder
    let cmp = bigint.compare(bigint.shift_left(rem, 1), den)
    if cmp > 0 or (cmp == 0 and bigint.is_odd(q)) then {
        q = bigint.add(q, bigint.from_integer(1))
    }
    let mut_text = bigint.to_string(q)
    let mutable text = mut_text
    while text.length() <= prec {
        text = "0" + text
    }
    if prec == 0 then { return text }
    let split = text.length() - prec
    return text[from 0 until split] + "." + text[from split until text.length()]
}

function bigfloat_rounded_bits(value: Rat, n: integer, mode: integer) -> (BigInt, integer) {
    let abs_num = bigint.abs(value.num)
    let den = value.den
    let (rounded, accuracy) = bigfloat_round_rat(value, n, mode)
    let r_abs = bigint.abs(rounded.num)
    let r_den = rounded.den
    let e = bigfloat_binary_exponent(r_abs, r_den)
    let scale = n - e
    let mutable q = bigint.from_integer(0)
    if scale >= 0 then {
        q = bigint.div(bigint.shift_left(r_abs, scale), r_den)
    } else {
        q = bigint.div(r_abs, bigint.shift_left(r_den, -scale))
    }
    return (q, e)
}

function bigfloat_min_prec_for(f: BigFloat) -> integer {
    if f.inf then { return 0 }
    if bigrat_sign(f.value) == 0 then { return 0 }
    let num = bigint.abs(bigrat.num(f.value))
    let den = bigrat.denom(f.value)
    let mutable temp = den
    let mutable is_pow2 = true
    while bigint.compare(temp, bigint.from_integer(1)) > 0 {
        if bigint.is_odd(temp) then {
            is_pow2 = false
            break
        }
        temp = bigint.div(temp, bigint.from_integer(2))
    }
    if not is_pow2 then { return f.prec }
    let tz = bigint.trailing_zero_bits(num)
    let bits = bigint.bit_length(num) - tz
    if bits < 1 then { return 1 }
    return bits
}

function bigfloat_hex_fraction_digits(q: BigInt, n_bits: integer, uppercase: boolean) -> string {
    let bits_text = bigfloat_bigint_binary(q, n_bits)
    // Drop the leading implicit 1 and group the remaining bits into nibbles.
    let mutable fraction = ""
    if bits_text.length() > 1 then {
        fraction = bits_text[from 1 until bits_text.length()]
    }
    while (fraction.length() % 4) != 0 {
        fraction = fraction + "0"
    }
    let mutable out = new_string_builder()
    let mutable i = 0
    while i < fraction.length() {
        let mutable nib = 0
        let mutable j = 0
        while j < 4 {
            nib = nib * 2
            if fraction[i + j] == '1' then { nib = nib + 1 }
            j += 1
        }
        if nib < 10 then {
            out.append_char((48 + nib) as character)
        } else if uppercase then {
            out.append_char((65 + nib - 10) as character)
        } else {
            out.append_char((97 + nib - 10) as character)
        }
        i += 4
    }
    return out.to_string()
}

function bigfloat_bigint_binary(q: BigInt, n_bits: integer) -> string {
    let mutable out = new_string_builder()
    let mutable i = n_bits - 1
    while i >= 0 {
        if bigint.bit(q, i) == 1 then {
            out.append_char('1')
        } else {
            out.append_char('0')
        }
        i -= 1
    }
    return out.to_string()
}

function bigfloat_hex_mantissa_digits(q: BigInt, n_bits: integer, uppercase: boolean) -> string {
    let bits_text = bigfloat_bigint_binary(q, n_bits)
    let mutable padded_bits = bits_text
    while (padded_bits.length() % 4) != 0 {
        padded_bits = padded_bits + "0"
    }
    let mutable out = new_string_builder()
    let mutable i = 0
    while i < padded_bits.length() {
        let mutable nib = 0
        let mutable j = 0
        while j < 4 {
            nib = nib * 2
            if padded_bits[i + j] == '1' then { nib = nib + 1 }
            j += 1
        }
        if nib < 10 then {
            out.append_char((48 + nib) as character)
        } else if uppercase then {
            out.append_char((65 + nib - 10) as character)
        } else {
            out.append_char((97 + nib - 10) as character)
        }
        i += 4
    }
    return out.to_string()
}

function bigfloat_hex_p_format(f: BigFloat, upper: boolean) -> string {
    let p = f.prec
    let (q, e) = bigfloat_rounded_bits(f.value, p, f.mode)
    let frac_all = bigfloat_hex_mantissa_digits(q, p, upper)
    let mutable end = frac_all.length()
    while end > 0 and frac_all[end - 1] == '0' {
        end -= 1
    }
    let frac = frac_all[from 0 until end]
    let mutable out = "0x."
    if upper then { out = "0X." }
    out = out + frac + "p"
    if e >= 0 then { out = out + "+" + string(e) } else { out = out + string(e) }
    return out
}

function bigfloat_hex_x_format(f: BigFloat, prec: integer, upper: boolean) -> string {
    let mutable n_bits = 0
    if prec < 0 then {
        let minp = bigfloat_min_prec_for(f)
        n_bits = 1 + ((minp - 1 + 3) / 4) * 4
    } else {
        n_bits = 1 + 4 * prec
    }
    let (q, e) = bigfloat_rounded_bits(f.value, n_bits, f.mode)
    let frac = bigfloat_hex_fraction_digits(q, n_bits, upper)
    let mutable out = "0x1"
    if upper then { out = "0X1" }
    if prec >= 0 then {
        let mutable padded = frac
        while padded.length() < prec {
            padded = padded + "0"
        }
        if prec == 0 then {
            // no fractional digits
        } else if padded.length() > prec then {
            out = out + "." + padded[from 0 until prec]
        } else {
            out = out + "." + padded
        }
    } else if frac.length() > 0 then {
        out = out + "." + frac
    }
    let exp10 = e - 1
    out = out + "p"
    let mutable magnitude = exp10
    if magnitude < 0 then {
        out = out + "-"
        magnitude = -magnitude
    } else {
        out = out + "+"
    }
    if magnitude < 10 then { out = out + "0" }
    out = out + string(magnitude)
    return out
}

function bigfloat_format_text(f: BigFloat, form: character, prec: integer) -> string {
    let negative = bigfloat_signbit(f)
    let mutable sign = ""
    if negative then { sign = "-" }
    if f.inf then {
        if negative then { return "-Inf" }
        return "+Inf"
    }
    if bigrat_sign(f.value) == 0 then {
        if form == 'e' or form == 'E' then {
            let expc = 'e'
            if form == 'E' then { return sign + "0." + strings.repeat("0", prec) + "E+00" }
            return sign + "0." + strings.repeat("0", prec) + "e+00"
        }
        if form == 'f' or form == 'F' then {
            if prec > 0 then { return sign + "0." + strings.repeat("0", prec) }
            return sign + "0"
        }
        if form == 'x' or form == 'X' then {
            let upper = form == 'X'
            let mutable out = "0x0"
            if upper then { out = "0X0" }
            if prec > 0 then { out = out + "." + strings.repeat("0", prec) }
            out = out + "p+00"
            return sign + out
        }
        if form == 'b' or form == 'p' then {
            return sign + "0"
        }
        return sign + "0"
    }
    let abs_num = bigint.abs(bigrat.num(f.value))
    let den = bigrat.denom(f.value)
    if form == 'b' then {
        let p = f.prec
        let (q, e) = bigfloat_rounded_bits(f.value, p, f.mode)
        let qtext = bigint.to_string(q)
        let exponent = e - p
        if exponent >= 0 then {
            return sign + qtext + "p+" + string(exponent)
        }
        return sign + qtext + "p" + string(exponent)
    }
    if form == 'p' then {
        return sign + bigfloat_hex_p_format(f, false)
    }
    if form == 'x' or form == 'X' then {
        return sign + bigfloat_hex_x_format(f, prec, form == 'X')
    }
    if form == 'e' or form == 'E' then {
        let mutable ec = 'e'
        if form == 'E' then { ec = 'E' }
        let mutable digits = ""
        let mutable exp = 0
        if prec < 0 then {
            let (sd, se) = bigfloat_shortest_digits(f)
            digits = bigfloat_trim_decimal_zeros(sd)
            exp = se
            return sign + bigfloat_format_exp_from_digits(digits, exp, digits.length() - 1, ec)
        }
        let (sd, se) = bigfloat_decimal_digits(abs_num, den, prec + 1, bigfloat_decimal_exp(abs_num, den))
        return sign + bigfloat_format_exp_from_digits(sd, se, prec, ec)
    }
    if form == 'f' or form == 'F' then {
        let mutable actual_prec = prec
        if actual_prec < 0 then {
            let (sd, se) = bigfloat_shortest_digits(f)
            let digits = bigfloat_trim_decimal_zeros(sd)
            let frac = digits.length() - se
            if frac < 0 then { actual_prec = 0 } else { actual_prec = frac }
            return sign + bigfloat_format_fixed_from_digits(digits, se, actual_prec)
        }
        return sign + bigfloat_fixed_scaled_round(f, actual_prec)
    }
    if form == 'g' or form == 'G' then {
        let upper = form == 'G'
        let div_char = 'e'
        let fix_form = 'f'
        let mutable exp_char = div_char
        if upper then { exp_char = 'E' }
        let mutable requested = prec
        if requested < 0 then {
            let (sd, se) = bigfloat_shortest_digits(f)
            let digits = bigfloat_trim_decimal_zeros(sd)
            let exp10 = se - 1
            if exp10 < -4 or exp10 >= 6 then {
                return sign + bigfloat_format_exp_from_digits(digits, se, digits.length() - 1, exp_char)
            }
            let mutable frac = digits.length() - se
            if frac < 0 then { frac = 0 }
            return sign + bigfloat_format_fixed_from_digits(digits, se, frac)
        }
        if requested == 0 then { requested = 1 }
        let (sd, se) = bigfloat_decimal_digits(abs_num, den, requested, bigfloat_decimal_exp(abs_num, den))
        let digits = bigfloat_trim_decimal_zeros(sd)
        let exp10 = se - 1
        if exp10 < -4 or exp10 >= requested then {
            let prec_e = digits.length() - 1
            return sign + bigfloat_format_exp_from_digits(digits, se, prec_e, exp_char)
        }
        let mutable frac = requested - se
        if requested > se then { frac = digits.length() - se }
        if frac < 0 then { frac = 0 }
        return sign + bigfloat_format_fixed_from_digits(digits, se, frac)
    }
    return sign + "%" + string(form)
}

function bigfloat_string(f: BigFloat) -> string {
    return bigfloat_format_text(f, 'g', 10)
}

function bigfloat_text(f: BigFloat, form: string = "g", prec: integer = -1) -> string {
    if form.length() == 0 then { return bigfloat_format_text(f, 'g', prec) }
    return bigfloat_format_text(f, form[0], prec)
}

function bigfloat_format(f: BigFloat, form: string = "g", prec: integer = -1) -> string {
    // Accept either a bare verb letter or a printf-style format specifier such
    // as "%+.3e"; missing precision uses the shortest representation.
    let mutable spec = form
    let mutable flags = ""
    let mutable width = 0
    let mutable local_prec = prec
    let mutable verb = 'g'
    if spec.length() == 0 then { spec = "g" }
    let mutable start = 0
    if spec[0] == '%' then { start = 1 }
    let mutable i = start
    while i < spec.length() {
        let ch = spec[i]
        if ch == '+' or ch == '-' or ch == ' ' or ch == '#' or ch == '0' then {
            flags = flags + string(ch)
            i += 1
        } else {
            break
        }
    }
    let mutable width_start = i
    while i < spec.length() and spec[i] >= '0' and spec[i] <= '9' {
        i += 1
    }
    if i > width_start then {
        width = 0
        let mutable k = width_start
        while k < i {
            width = width * 10 + ((spec[k] as integer) - 48)
            k += 1
        }
    }
    if i < spec.length() and spec[i] == '.' then {
        i += 1
        let mutable p = 0
        let mutable has_any = false
        while i < spec.length() and spec[i] >= '0' and spec[i] <= '9' {
            p = p * 10 + ((spec[i] as integer) - 48)
            has_any = true
            i += 1
        }
        if has_any then { local_prec = p } else { local_prec = 0 }
    }
    if i < spec.length() then { verb = spec[i] }
    let mut_body = bigfloat_format_text(f, verb, local_prec)
    let has_plus = strings.contains_char(flags, '+')
    let has_space = strings.contains_char(flags, ' ')
    let has_minus = strings.contains_char(flags, '-')
    let has_zero = strings.contains_char(flags, '0')
    let mutable body = mut_body
    if body.length() > 0 and body[0] != '-' and body[0] != '+' then {
        if has_plus then { body = "+" + body }
        else if has_space then { body = " " + body }
    }
    if width > body.length() then {
        let pad_count = width - body.length()
        if has_minus then {
            body = body + strings.repeat(" ", pad_count)
        } else if has_zero and body.length() > 0 and (body[0] == '-' or body[0] == '+' or body[0] == ' ') then {
            body = string(body[0]) + strings.repeat("0", pad_count) + body[from 1 until body.length()]
        } else if has_zero then {
            body = strings.repeat("0", pad_count) + body
        } else {
            body = strings.repeat(" ", pad_count) + body
        }
    }
    return body
}

function bigfloat_append_text(f: BigFloat, text: string) -> string {
    return bigfloat_string(f) + text
}

function bigfloat_marshal_text(f: BigFloat) -> string {
    return bigfloat_text(f, "g", -1)
}

function bigfloat_unmarshal_text(f: BigFloat, text: string) -> (BigFloat, boolean) {
    return bigfloat_set_string(f, text)
}

function bigfloat_scan(f: BigFloat, text: string) -> (BigFloat, boolean) {
    return bigfloat_set_string(f, text)
}

function bigfloat_append(f: BigFloat, data: Bytes) -> Bytes {
    let text = bigfloat_text(f, "g", -1)
    let mutable i = 0
    while i < text.length() {
        bytes.append(data, text[i] as integer)
        i += 1
    }
    return data
}

function bigfloat_gob_encode(f: BigFloat) -> Bytes {
    let data = bytes.new(0)
    return bigfloat_append(f, data)
}

function bigfloat_gob_decode(f: BigFloat, data: Bytes) -> BigFloat {
    let length = bytes.length(data)
    let mutable out = new_string_builder()
    let mutable i = 0
    while i < length {
        out.append_char(bytes.at(data, i) as character)
        i += 1
    }
    let res = bigfloat_set_string(f, out.to_string())
    return res[0]
}

function bigfloat_new_int64(x: integer, prec: integer = 53) -> BigFloat {
    return bigfloat_set_int64(bigfloat_new(prec), x)
}

function bigfloat_new_float64(x: float, prec: integer = 53) -> BigFloat {
    return bigfloat_set_float64(bigfloat_new(prec), x)
}

function bigfloat_new_rat(r: Rat, prec: integer = 53) -> BigFloat {
    return bigfloat_set_rat(bigfloat_new(prec), r)
}

function bigfloat_new_string(text: string, prec: integer = 53) -> (BigFloat, boolean) {
    return bigfloat_set_string(bigfloat_new(prec), text)
}

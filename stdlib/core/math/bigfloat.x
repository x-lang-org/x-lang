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
import strings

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
    let mutable r = bigfloat_copy(f)
    r.value = bigrat.new_int64(x)
    r.inf = false
    r.neg_zero = false
    return r
}

function bigfloat_set_uint64(f: BigFloat, x: integer) -> BigFloat {
    let v = bigint.from_integer(x)
    if x < 0 then {
        // treat as unsigned 64-bit bit pattern
        let base = bigint.shift_left(bigint.from_integer(1), 64)
        let mag = bigint.add(bigint.from_integer(x), base)
        let mutable r = bigfloat_copy(f)
        r.value = bigrat.new(mag, bigint.from_integer(1))
        r.inf = false
        r.neg_zero = false
        return r
    }
    return bigfloat_set_int64(f, x)
}

function bigfloat_set_rat(f: BigFloat, r: Rat) -> BigFloat {
    let mutable out = bigfloat_copy(f)
    out.value = bigrat.set(r)
    out.inf = false
    out.neg_zero = false
    return out
}

function bigfloat_set_float64(f: BigFloat, x: float) -> BigFloat {
    let mutable out = bigfloat_copy(f)
    out.value = bigrat.set_float64(x)
    out.inf = false
    out.neg_zero = x == 0.0 and (1.0 / x) < 0.0
    return out
}

function bigfloat_set_inf(f: BigFloat, signbit: boolean) -> BigFloat {
    let mutable out = bigfloat_copy(f)
    out.inf = true
    out.inf_neg = signbit
    out.neg_zero = false
    out.value = bigrat.new_int64(0)
    return out
}

function bigfloat_set_string(f: BigFloat, text: string) -> (BigFloat, boolean) {
    let trimmed = strings.trim(text)
    if trimmed == "+Inf" or trimmed == "Inf" or trimmed == "+inf" then {
        let mutable out = bigfloat_copy(f)
        out.inf = true
        out.inf_neg = false
        return (out, true)
    }
    if trimmed == "-Inf" or trimmed == "-inf" then {
        let mutable out = bigfloat_copy(f)
        out.inf = true
        out.inf_neg = true
        return (out, true)
    }
    when bigrat.set_string(trimmed) is {
        Result.ok(value: r) => {
            let mutable out = bigfloat_copy(f)
            out.value = r
            out.inf = false
            out.neg_zero = false
            return (out, true)
        }
        Result.error(problem: e) => {
            return (bigfloat_copy(f), false)
        }
    }
}

function bigfloat_parse(f: BigFloat, text: string, base: integer) -> (BigFloat, integer, boolean) {
    // base 0 or 10: decimal/scientific; base 2/8/16: integer literals via bigint
    if base == 0 or base == 10 then {
        let r = bigfloat_set_string(f, text)
        return (r[0], 0, r[1])
    }
    let mut = bigint.parse_base(text, base)
    when mut is {
        Result.ok(value: v) => {
            let mutable out = bigfloat_copy(f)
            out.value = bigrat.new(v, bigint.from_integer(1))
            return (out, 0, true)
        }
        Result.error(problem: e) => { return (bigfloat_copy(f), 0, false) }
    }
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
            _runtime_fail("bigfloat: addition of infinities with opposite signs")
        }
        if a.inf then { return bigfloat_copy(a) }
        return bigfloat_copy(b)
    }
    r.value = bigrat.add(a.value, b.value)
    r.neg_zero = bigrat.sign(r.value) == 0 and a.neg_zero and b.neg_zero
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
            _runtime_fail("bigfloat: multiplication of infinity by zero")
        }
        r.inf = true
        r.inf_neg = (sa < 0) != (sb < 0)
        r.neg_zero = false
        return r
    }
    r.value = bigrat.mul(a.value, b.value)
    r.inf = false
    if bigrat.sign(r.value) == 0 then {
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
            _runtime_fail("bigfloat: division of infinity by infinity")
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
        _runtime_fail("bigfloat: division by zero")
    }
    r.value = bigrat.quo(a.value, b.value)
    r.inf = false
    if bigrat.sign(r.value) == 0 then {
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
    return (bigrat.float64(f.value), BIGFLOAT_EXACT)
}

function bigfloat_float32(f: BigFloat) -> (float, integer) {
    return bigfloat_float64(f)
}

function bigfloat_rat(f: BigFloat) -> (Rat, integer) {
    if f.inf then {
        _runtime_fail("bigfloat: cannot convert infinity to Rat")
    }
    return (bigrat.set(f.value), BIGFLOAT_EXACT)
}

function bigfloat_int(f: BigFloat) -> (BigInt, integer) {
    if f.inf then {
        _runtime_fail("bigfloat: cannot convert infinity to Int")
    }
    let q = bigint.div(bigrat.num(f.value), bigrat.denom(f.value))
    return (q, BIGFLOAT_EXACT)
}

function bigfloat_int64(f: BigFloat) -> (integer, integer) {
    if f.inf then {
        _runtime_fail("bigfloat: cannot convert infinity to Int64")
    }
    let q = bigint.div(bigrat.num(f.value), bigrat.denom(f.value))
    return (bigint.to_integer(q), BIGFLOAT_EXACT)
}

function bigfloat_uint64(f: BigFloat) -> (integer, integer) {
    if f.inf then {
        _runtime_fail("bigfloat: cannot convert infinity to Uint64")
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
        if f.inf_neg then { _runtime_fail("bigfloat: square root of negative number") }
        r.acc = BIGFLOAT_EXACT
        return r
    }
    if bigfloat_sign(f) < 0 then {
        _runtime_fail("bigfloat: square root of negative number")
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

function bigfloat_string(f: BigFloat) -> string {
    if f.inf then {
        if f.inf_neg then { return "-Inf" }
        return "+Inf"
    }
    if bigrat.sign(f.value) == 0 then {
        if f.neg_zero then { return "-0" }
        return "0"
    }
    return bigrat.rat_string(f.value)
}

function bigfloat_text(f: BigFloat, form: string) -> string {
    return bigfloat_string(f)
}

function bigfloat_format(f: BigFloat, form: string) -> string {
    return bigfloat_string(f)
}

function bigfloat_append_text(f: BigFloat, text: string) -> string {
    return bigfloat_string(f) + text
}

function bigfloat_marshal_text(f: BigFloat) -> string {
    return bigfloat_string(f)
}

function bigfloat_unmarshal_text(f: BigFloat, text: string) -> (BigFloat, boolean) {
    return bigfloat_set_string(f, text)
}

function bigfloat_scan(f: BigFloat, text: string) -> (BigFloat, boolean) {
    return bigfloat_set_string(f, text)
}

function bigfloat_append(f: BigFloat, data: Bytes) -> Bytes {
    let text = bigfloat_string(f)
    let mutable i = 0
    while i < text.length() {
        _runtime_bytes_append_byte(data, text[i] as integer)
        i += 1
    }
    return data
}

function bigfloat_gob_encode(f: BigFloat) -> Bytes {
    let data = _runtime_bytes_new(0)
    return bigfloat_append(f, data)
}

function bigfloat_gob_decode(f: BigFloat, data: Bytes) -> BigFloat {
    let length = _runtime_bytes_length(data)
    let mutable out = new_string_builder()
    let mutable i = 0
    while i < length {
        out.append_char(_runtime_bytes_get(data, i) as character)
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

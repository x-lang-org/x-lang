// X standard library: arbitrary-precision rational numbers (module bigrat)
//
// Implements the public API of Go's math/big.Rat: exact rational arithmetic
// on top of bigint, parsing of "a/b" and decimal fractions, FloatString,
// Float64/Float32 conversion, Num/Denom extraction, Sign, IsInt, Inv,
// P/Q string forms and SetString/Scan/Text.

module bigrat

import bigint
import bytes
import errors
import math
import parse
import strings

record Rat {
    num: BigInt,
    den: BigInt,
}

function bigrat_reduce(num: BigInt, den: BigInt) -> Rat {
    if bigint.is_zero(den) then {
        errors.panic("bigrat: division by zero")
    }
    let mutable n = num
    let mutable d = den
    if bigint.is_negative(d) then {
        n = bigint.negate(n)
        d = bigint.negate(d)
    }
    if bigint.is_zero(n) then {
        return Rat(num: bigint.from_integer(0), den: bigint.from_integer(1))
    }
    let g = bigint.gcd(bigint.abs(n), bigint.abs(d))
    if bigint.compare(g, bigint.from_integer(1)) == 0 then {
        return Rat(num: n, den: d)
    }
    return Rat(num: bigint.div(n, g), den: bigint.div(d, g))
}

function bigrat_new(num: BigInt, den: BigInt) -> Rat {
    if bigint.is_zero(den) then {
        return Rat(num: bigint.from_integer(0), den: bigint.from_integer(0))
    }
    return bigrat_reduce(num, den)
}

function bigrat_new_int64(num: integer) -> Rat {
    return Rat(num: bigint.from_integer(num), den: bigint.from_integer(1))
}

function bigrat_set_frac64(num: integer, den: integer) -> Rat {
    if den == 0 then {
        return Rat(num: bigint.from_integer(0), den: bigint.from_integer(0))
    }
    return bigrat_new(bigint.from_integer(num), bigint.from_integer(den))
}

function bigrat_set_string(text: string) -> Result<Rat, Error> {
    let mutable s = strings.trim(text)
    if s.length() == 0 then {
        return Result.error(problem: errors.new(kind: ErrorKind.invalid_input, message: "rat.SetString: empty string"))
    }
    let mutable sign = 1
    if s[0] == '+' then {
        s = s[from 1 until s.length()]
    } else if s[0] == '-' then {
        sign = -1
        s = s[from 1 until s.length()]
    }
    if s.length() == 0 then {
        return Result.error(problem: errors.new(kind: ErrorKind.invalid_input, message: "rat.SetString: invalid syntax"))
    }
    let mutable slash = -1
    let mutable i = 0
    while i < s.length() {
        if s[i] == '/' then {
            if slash >= 0 then {
                return Result.error(problem: errors.new(kind: ErrorKind.invalid_input, message: "rat.SetString: multiple slashes"))
            }
            slash = i
        }
        i += 1
    }
    if slash >= 0 then {
        let num_text = s[from 0 until slash]
        let den_text = s[from slash + 1 until s.length()]
        let mutable num = bigint.from_integer(0)
        let mutable ok = true
        // allow base prefixes on numerator and denominator like Go does
        let num_parsed = bigint_parse_auto(num_text)
        let den_parsed = bigint_parse_auto(den_text)
        when num_parsed is {
            Result.ok(value: n) => { num = n }
            Result.error(problem: e) => { ok = false }
        }
        when den_parsed is {
            Result.ok(value: d) => {
                if bigint.is_zero(d) then {
                    return Result.error(problem: errors.new(kind: ErrorKind.invalid_input, message: "rat.SetString: division by zero"))
                }
                if not ok then {
                    return Result.error(problem: errors.new(kind: ErrorKind.invalid_input, message: "rat.SetString: invalid syntax"))
                }
                let mutable n2 = num
                if sign < 0 then { n2 = bigint.negate(n2) }
                return Result.ok(value: bigrat_new(n2, d))
            }
            Result.error(problem: e) => {
                return Result.error(problem: errors.new(kind: ErrorKind.invalid_input, message: "rat.SetString: invalid syntax"))
            }
        }
    }
    // decimal or fraction with '.' and optional exponent
    let mutable exp_pos = -1
    i = 0
    while i < s.length() {
        if s[i] == 'e' or s[i] == 'E' then { exp_pos = i }
        i += 1
    }
    let mutable exponent = 0
    let mutable mantissa = s
    if exp_pos >= 0 then {
        mantissa = s[from 0 until exp_pos]
        let mutable etext = s[from exp_pos + 1 until s.length()]
        let mutable eneg = false
        if etext.length() > 0 and etext[0] == '-' then {
            eneg = true
            etext = etext[from 1 until etext.length()]
        } else if etext.length() > 0 and etext[0] == '+' then {
            etext = etext[from 1 until etext.length()]
        }
        exponent = 0
        if etext.length() == 0 then {
            return Result.error(problem: errors.new(kind: ErrorKind.invalid_input, message: "rat.SetString: missing exponent digits"))
        }
        let mutable digit_i = 0
        while digit_i < etext.length() {
            let ch = etext[digit_i]
            if ch >= '0' and ch <= '9' then {
                exponent = exponent * 10 + ((ch as integer) - 48)
            } else {
                return Result.error(problem: errors.new(kind: ErrorKind.invalid_input, message: "rat.SetString: invalid exponent"))
            }
            digit_i += 1
        }
        if eneg then {
            exponent = 0 - exponent
        }
    }
    let mutable dot = -1
    i = 0
    while i < mantissa.length() {
        if mantissa[i] == '.' then {
            if dot >= 0 then {
                return Result.error(problem: errors.new(kind: ErrorKind.invalid_input, message: "rat.SetString: multiple dots"))
            }
            dot = i
        }
        i += 1
    }
    let mutable digits = mantissa
    let mutable frac_digits = 0
    if dot >= 0 then {
        digits = mantissa[from 0 until dot] + mantissa[from dot + 1 until mantissa.length()]
        frac_digits = mantissa.length() - dot - 1
    }
    let mutable num = bigint.from_integer(0)
    i = 0
    let mutable any_digit = false
    while i < digits.length() {
        let ch = digits[i]
        if ch >= '0' and ch <= '9' then {
            any_digit = true
            num = bigint.add(bigint.mul(num, bigint.from_integer(10)), bigint.from_integer((ch as integer) - 48))
        } else {
            return Result.error(problem: errors.new(kind: ErrorKind.invalid_input, message: "rat.SetString: invalid digit"))
        }
        i += 1
    }
    if not any_digit then {
        return Result.error(problem: errors.new(kind: ErrorKind.invalid_input, message: "rat.SetString: no digits"))
    }
    let scale = exponent - frac_digits
    let mutable den = bigint.from_integer(1)
    if scale > 0 then {
        let mutable k = 0
        while k < scale {
            num = bigint.mul(num, bigint.from_integer(10))
            k += 1
        }
    } else if scale < 0 then {
        let mutable k = 0
        let neg_scale = 0 - scale
        while k < neg_scale {
            den = bigint.mul(den, bigint.from_integer(10))
            k += 1
        }
    }
    if sign < 0 then { num = bigint.negate(num) }
    return Result.ok(value: bigrat_new(num, den))
}

function bigint_parse_auto(text: string) -> Result<BigInt, Error> {
    let mutable s = text
    if s.length() == 0 then {
        return Result.error(problem: errors.new(kind: ErrorKind.invalid_input, message: "empty integer"))
    }
    let mutable base = 10
    let mutable negative = false
    if s[0] == '+' then { s = s[from 1 until s.length()] }
    else if s[0] == '-' then {
        negative = true
        s = s[from 1 until s.length()]
    }
    if s.length() >= 2 and s[0] == '0' then {
        if s[1] == 'x' or s[1] == 'X' then {
            base = 16
            s = s[from 2 until s.length()]
        } else if s[1] == 'b' or s[1] == 'B' then {
            base = 2
            s = s[from 2 until s.length()]
        } else if s[1] == 'o' or s[1] == 'O' then {
            base = 8
            s = s[from 2 until s.length()]
        }
    }
    when bigint.parse_base(s, base) is {
        Result.ok(value: mag) => {
            if negative then { return Result.ok(value: bigint.negate(mag)) }
            return Result.ok(value: mag)
        }
        Result.error(problem: e) => {
            return Result.error(problem: errors.new(kind: ErrorKind.invalid_input, message: "invalid integer"))
        }
    }
}

function bigrat_num(r: Rat) -> BigInt {
    return r.num
}

function bigrat_denom(r: Rat) -> BigInt {
    return r.den
}

function bigrat_sign(r: Rat) -> integer {
    return bigint.sign(r.num)
}

function bigrat_is_int(r: Rat) -> boolean {
    return bigint.compare(r.den, bigint.from_integer(1)) == 0
}

function bigrat_add(a: Rat, b: Rat) -> Rat {
    return bigrat_new(bigint.add(bigint.mul(a.num, b.den), bigint.mul(b.num, a.den)), bigint.mul(a.den, b.den))
}

function bigrat_sub(a: Rat, b: Rat) -> Rat {
    return bigrat_new(bigint.sub(bigint.mul(a.num, b.den), bigint.mul(b.num, a.den)), bigint.mul(a.den, b.den))
}

function bigrat_mul(a: Rat, b: Rat) -> Rat {
    return bigrat_new(bigint.mul(a.num, b.num), bigint.mul(a.den, b.den))
}

function bigrat_quo(a: Rat, b: Rat) -> Rat {
    if bigint.is_zero(b.num) then {
        errors.panic("bigrat: division by zero")
    }
    return bigrat_new(bigint.mul(a.num, b.den), bigint.mul(a.den, b.num))
}

function bigrat_inv(r: Rat) -> Rat {
    if bigint.is_zero(r.num) then {
        errors.panic("bigrat: division by zero")
    }
    return bigrat_new(r.den, r.num)
}

function bigrat_neg(r: Rat) -> Rat {
    return Rat(num: bigint.negate(r.num), den: r.den)
}

function bigrat_abs(r: Rat) -> Rat {
    return Rat(num: bigint.abs(r.num), den: r.den)
}

function bigrat_cmp(a: Rat, b: Rat) -> integer {
    return bigint.compare(bigint.mul(a.num, b.den), bigint.mul(b.num, a.den))
}

function bigrat_rat_string(r: Rat) -> string {
    if bigint.is_zero(r.den) then {
        return "0/0"
    }
    if bigint.compare(r.den, bigint.from_integer(1)) == 0 then {
        return bigint.to_string(r.num)
    }
    return bigint.to_string(r.num) + "/" + bigint.to_string(r.den)
}

function bigrat_string(r: Rat) -> string {
    return bigrat_rat_string(r)
}

function bigrat_float_string(r: Rat, prec: integer) -> string {
    if bigint.is_zero(r.den) then {
        return "0"
    }
    if prec <= 0 then {
        // round to integer
        let dm = bigint.divmod(r.num, r.den)
        let q = dm.quotient
        let rem = dm.remainder
        let twice = bigint.mul(bigint.abs(rem), bigint.from_integer(2))
        if bigint.compare(twice, r.den) >= 0 then {
            if bigint.is_negative(r.num) then {
                return bigint.to_string(bigint.sub(q, bigint.from_integer(1)))
            }
            return bigint.to_string(bigint.add(q, bigint.from_integer(1)))
        }
        return bigint.to_string(q)
    }
    // Compute scaled = |num| * 10^prec / den with rounding half away from zero
    let mutable scale = bigint.from_integer(1)
    let mutable k = 0
    while k < prec {
        scale = bigint.mul(scale, bigint.from_integer(10))
        k += 1
    }
    let mutable negative = bigint.is_negative(r.num)
    let abs_num = bigint.abs(r.num)
    let scaled_num = bigint.mul(abs_num, scale)
    let dm = bigint.divmod(scaled_num, r.den)
    let mutable q = dm.quotient
    let rem = dm.remainder
    if bigint.compare(bigint.mul(rem, bigint.from_integer(2)), r.den) >= 0 then {
        q = bigint.add(q, bigint.from_integer(1))
    }
    let mutable padded = bigint.to_string(q)
    while padded.length() <= prec {
        padded = "0" + padded
    }
    let split = padded.length() - prec
    let int_part = padded[from 0 until split]
    let frac_part = padded[from split until padded.length()]
    let mutable out = int_part + "." + frac_part
    if negative and bigint.compare(q, bigint.from_integer(0)) != 0 then {
        out = "-" + out
    }
    return out
}

function bigrat_float64(r: Rat) -> float {
    let d = bigint.float64(r.den)
    if d == 0.0 then { return 0.0 }
    return bigint.float64(r.num) / d
}

function bigrat_float32(r: Rat) -> float {
    return bigrat_float64(r)
}

function bigrat_set_float64_pair(value: float) -> (Rat, boolean) {
    if math.is_nan(value) or math.is_infinite(value) then {
        return (Rat(num: bigint.from_integer(0), den: bigint.from_integer(1)), false)
    }
    let bits = math.to_bits(value)
    let negative = bits < 0
    let magnitude = bits & 9223372036854775807
    let exponent_field = (magnitude >> 52) & 2047
    let fraction = magnitude & 4503599627370495
    if exponent_field == 0 and fraction == 0 then {
        return (Rat(num: bigint.from_integer(0), den: bigint.from_integer(1)), true)
    }
    let mutable significand = bigint.from_integer(0)
    let mutable shift = 0
    if exponent_field == 0 then {
        significand = bigint.from_integer(fraction)
        shift = -1074
    } else {
        significand = bigint.add(bigint.from_integer(fraction), bigint.shift_left(bigint.from_integer(1), 52))
        shift = exponent_field - 1075
    }
    let mutable num = significand
    let mutable den = bigint.from_integer(1)
    if shift >= 0 then {
        num = bigint.shift_left(significand, shift)
    } else {
        den = bigint.shift_left(den, -shift)
    }
    if negative then { num = bigint.negate(num) }
    return (bigrat_new(num, den), true)
}

function bigrat_set_float64(value: float) -> Rat {
    let (result_rat, exact_flag) = bigrat_set_float64_pair(value)
    return result_rat
}

function bigrat_set_int64(value: integer) -> Rat {
    return bigrat_new_int64(value)
}

function bigrat_set_int(value: BigInt) -> Rat {
    return Rat(num: bigint.copy(value), den: bigint.from_integer(1))
}

function bigrat_set(r: Rat) -> Rat {
    return Rat(num: bigint.copy(r.num), den: bigint.copy(r.den))
}

function bigrat_scan(text: string) -> Result<Rat, Error> {
    return bigrat_set_string(text)
}

function bigrat_marshal_text(r: Rat) -> string {
    return bigrat_rat_string(r)
}

function bigrat_unmarshal_text(text: string) -> Result<Rat, Error> {
    return bigrat_set_string(text)
}

function bigrat_append_text(r: Rat, data: Bytes) -> Bytes {
    let text = bigrat_rat_string(r)
    bytes.append_string(data, text)
    return data
}

function bigrat_float_prec(r: Rat) -> integer {
    if bigint.is_zero(r.den) then { return 0 }
    // number of bits needed for exact binary representation of 1/den if den is power of 2
    let d = r.den
    let mutable temp = d
    let mutable bits = 0
    while bigint.compare(temp, bigint.from_integer(1)) > 0 {
        if bigint.is_odd(temp) then { return 0 }
        temp = bigint.div(temp, bigint.from_integer(2))
        bits += 1
    }
    return bits
}

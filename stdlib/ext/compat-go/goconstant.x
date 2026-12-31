// X standard library: untyped Go constant values (module goconstant)
//
// Implements the public surface of Go's go/constant package for integers,
// exact rationals/floats, complex numbers, booleans and strings.  Real values
// are stored as big-integer numerator/denominator pairs using the bigint
// module; complex values carry two such pairs.

module goconstant

import bigint
import bytes
import errors
import parse
import strings

alias GoConstantKind = integer
constant GOCONSTANT_UNKNOWN = 0
constant GOCONSTANT_BOOL = 1
constant GOCONSTANT_STRING = 2
constant GOCONSTANT_INT = 3
constant GOCONSTANT_FLOAT = 4
constant GOCONSTANT_COMPLEX = 5

record GoConstant {
    kind: integer,
    num: BigInt,
    den: BigInt,
    re_num: BigInt,
    re_den: BigInt,
    im_num: BigInt,
    im_den: BigInt,
    text: string,
    boolean_value: boolean,
}

function goconstant_zero_big() -> BigInt {
    return bigint.from_integer(0)
}

function goconstant_one_big() -> BigInt {
    return bigint.from_integer(1)
}

function goconstant_unknown() -> GoConstant {
    return GoConstant(kind: GOCONSTANT_UNKNOWN, num: bigint.from_integer(0), den: bigint.from_integer(1), re_num: bigint.from_integer(0), re_den: bigint.from_integer(1), im_num: bigint.from_integer(0), im_den: bigint.from_integer(1), text: "unknown", boolean_value: false)
}

function goconstant_make_bool(value: boolean) -> GoConstant {
    let mutable r = goconstant_unknown()
    r.kind = GOCONSTANT_BOOL
    r.boolean_value = value
    let mutable text_value = "false"
    if value then { text_value = "true" }
    r.text = text_value
    return r
}

function goconstant_make_string(text: string) -> GoConstant {
    let mutable r = goconstant_unknown()
    r.kind = GOCONSTANT_STRING
    r.text = text
    return r
}

function goconstant_make_int64(value: integer) -> GoConstant {
    let mutable r = goconstant_unknown()
    r.kind = GOCONSTANT_INT
    r.num = bigint.from_integer(value)
    r.text = bigint.to_string(r.num)
    return r
}

function goconstant_make_uint64(value: integer) -> GoConstant {
    let mutable r = goconstant_unknown()
    r.kind = GOCONSTANT_INT
    if value < 0 then {
        let base = bigint.shift_left(bigint.from_integer(1), 64)
        r.num = bigint.add(bigint.from_integer(value), base)
    } else {
        r.num = bigint.from_integer(value)
    }
    r.text = bigint.to_string(r.num)
    return r
}

function goconstant_pow10(exponent: integer) -> BigInt {
    let base = bigint.from_integer(10)
    let mutable result = bigint.from_integer(1)
    let mutable i = 0
    while i < exponent {
        result = bigint.mul(result, base)
        i += 1
    }
    return result
}

function goconstant_reduce(num: BigInt, den: BigInt) -> [BigInt] {
    let a = bigint.abs(num)
    let b = bigint.abs(den)
    if bigint.is_zero(b) then {
        return [num, bigint.from_integer(1)]
    }
    let g = bigint.gcd(a, b)
    if bigint.is_zero(g) or bigint.compare(g, bigint.from_integer(1)) == 0 then {
        return [num, den]
    }
    return [bigint.div(num, g), bigint.div(den, g)]
}

function goconstant_rat_string(num: BigInt, den: BigInt) -> string {
    if bigint.compare(den, bigint.from_integer(1)) == 0 or bigint.is_zero(den) then {
        return bigint.to_string(num)
    }
    return bigint.to_string(num) + "/" + bigint.to_string(den)
}

function goconstant_parse_decimal(text: string) -> GoConstant {
    let mutable r = goconstant_unknown()
    r.kind = GOCONSTANT_FLOAT
    let mutable s = text
    let mutable negative = false
    if s.length() > 0 and s[0] == '-' then {
        negative = true
        s = s[from 1 until s.length()]
    } else if s.length() > 0 and s[0] == '+' then {
        s = s[from 1 until s.length()]
    }
    let mutable exp_pos = -1
    let mutable i = 0
    while i < s.length() {
        if s[i] == 'e' or s[i] == 'E' then {
            exp_pos = i
        }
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
        exponent = parse.integer(etext)
        if eneg then { exponent = -exponent }
    }
    let mutable dot = -1
    i = 0
    while i < mantissa.length() {
        if mantissa[i] == '.' then { dot = i }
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
    while i < digits.length() {
        let ch = digits[i]
        if ch >= '0' and ch <= '9' then {
            num = bigint.add(bigint.mul(num, bigint.from_integer(10)), bigint.from_integer((ch as integer) - 48))
        }
        i += 1
    }
    let scale = exponent - frac_digits
    if negative then { num = bigint.negate(num) }
    if scale >= 0 then {
        r.num = bigint.mul(num, goconstant_pow10(scale))
        r.den = bigint.from_integer(1)
    } else {
        r.num = num
        r.den = goconstant_pow10(-scale)
    }
    let red = goconstant_reduce(r.num, r.den)
    r.num = red[0]
    r.den = red[1]
    r.text = goconstant_rat_string(r.num, r.den)
    return r
}

function goconstant_make_float64(value: float) -> GoConstant {
    return goconstant_parse_decimal(strings.fixed(value, 17))
}

function goconstant_float_to_rational(value: float) -> GoConstant {
    return goconstant_make_float64(value)
}

function goconstant_make_imag(value: GoConstant) -> GoConstant {
    let mutable r = goconstant_unknown()
    r.kind = GOCONSTANT_COMPLEX
    r.im_num = value.num
    r.im_den = value.den
    r.text = goconstant_exact_string(r)
    return r
}

function goconstant_make_unknown() -> GoConstant {
    return goconstant_unknown()
}

function goconstant_make_from_bytes(kind: integer, text: Bytes) -> GoConstant {
    if kind == GOCONSTANT_INT then {
        // Go constant.MakeFromBytes: little-endian magnitude bytes -> Int.
        let length = bytes.length(text)
        let mutable value = bigint.from_integer(0)
        let base = bigint.from_integer(256)
        let mutable i = length - 1
        while i >= 0 {
            let b = bytes.at(text, i) & 255
            value = bigint.add(bigint.mul(value, base), bigint.from_integer(b))
            i -= 1
        }
        let mutable r = goconstant_unknown()
        r.kind = GOCONSTANT_INT
        r.num = value
        r.text = bigint.to_string(value)
        return r
    }
    // Other literal kinds: decode UTF-8 text and parse as a literal.
    let length = bytes.length(text)
    let mutable out = new_string_builder()
    let mutable i = 0
    while i < length {
        out.append_char((bytes.at(text, i)) as character)
        i += 1
    }
    when goconstant_make_from_literal(kind, out.to_string(), 0) is {
        Result.ok(value: v) => { return v }
        Result.error(problem: e) => { return goconstant_unknown() }
    }
}

function goconstant_exact_string(value: GoConstant) -> string {
    if value.kind == GOCONSTANT_UNKNOWN then { return "unknown" }
    if value.kind == GOCONSTANT_BOOL then {
        if value.boolean_value then { return "true" }
        return "false"
    }
    if value.kind == GOCONSTANT_STRING then {
        return value.text
    }
    if value.kind == GOCONSTANT_INT then {
        return bigint.to_string(value.num)
    }
    if value.kind == GOCONSTANT_FLOAT then {
        return goconstant_rat_string(value.num, value.den)
    }
    let re = goconstant_rat_string(value.re_num, value.re_den)
    let im = goconstant_rat_string(value.im_num, value.im_den)
    return "(" + re + " + " + im + "i)"
}

function goconstant_kind(value: GoConstant) -> integer {
    return value.kind
}

function goconstant_val(value: GoConstant) -> GoConstant {
    return value
}

function goconstant_kind_string(kind: integer) -> string {
    if kind == GOCONSTANT_UNKNOWN then { return "Unknown" }
    if kind == GOCONSTANT_BOOL then { return "Bool" }
    if kind == GOCONSTANT_STRING then { return "String" }
    if kind == GOCONSTANT_INT then { return "Int" }
    if kind == GOCONSTANT_FLOAT then { return "Float" }
    if kind == GOCONSTANT_COMPLEX then { return "Complex" }
    return "Unknown"
}

function goconstant_value_string(value: GoConstant) -> string {
    if value.kind == GOCONSTANT_STRING then {
        return "\"" + value.text + "\""
    }
    return goconstant_exact_string(value)
}

function goconstant_to_int(value: GoConstant) -> GoConstant {
    let mutable r = goconstant_unknown()
    if value.kind == GOCONSTANT_INT then { return value }
    if value.kind == GOCONSTANT_FLOAT then {
        let q = bigint.div(value.num, value.den)
        r.kind = GOCONSTANT_INT
        r.num = q
        r.text = bigint.to_string(q)
        return r
    }
    return value
}

function goconstant_to_float(value: GoConstant) -> GoConstant {
    let mutable r = goconstant_unknown()
    if value.kind == GOCONSTANT_FLOAT then { return value }
    if value.kind == GOCONSTANT_INT then {
        r.kind = GOCONSTANT_FLOAT
        r.num = value.num
        r.den = bigint.from_integer(1)
        r.text = goconstant_rat_string(r.num, r.den)
        return r
    }
    return value
}

function goconstant_to_complex(value: GoConstant) -> GoConstant {
    let mutable r = goconstant_unknown()
    if value.kind == GOCONSTANT_COMPLEX then { return value }
    if value.kind == GOCONSTANT_INT or value.kind == GOCONSTANT_FLOAT then {
        r.kind = GOCONSTANT_COMPLEX
        r.re_num = value.num
        if value.kind == GOCONSTANT_INT then {
            r.re_den = bigint.from_integer(1)
        } else {
            r.re_den = value.den
        }
        return r
    }
    return value
}

function goconstant_sign(value: GoConstant) -> integer {
    if value.kind == GOCONSTANT_INT then {
        return bigint.sign(value.num)
    }
    if value.kind == GOCONSTANT_FLOAT then {
        let n = bigint.sign(value.num)
        if n == 0 then { return 0 }
        if bigint.is_negative(value.den) then { return -n }
        return n
    }
    return 0
}

function goconstant_compare(a: GoConstant, b: GoConstant) -> Option<integer> {
    if a.kind == GOCONSTANT_INT and b.kind == GOCONSTANT_INT then {
        return Option.some(value: bigint.compare(a.num, b.num))
    }
    if (a.kind == GOCONSTANT_INT or a.kind == GOCONSTANT_FLOAT) and (b.kind == GOCONSTANT_INT or b.kind == GOCONSTANT_FLOAT) then {
        let mutable ad = a.den
        if a.kind == GOCONSTANT_INT then { ad = bigint.from_integer(1) }
        let mutable bd = b.den
        if b.kind == GOCONSTANT_INT then { bd = bigint.from_integer(1) }
        return Option.some(value: bigint.compare(bigint.mul(a.num, bd), bigint.mul(b.num, ad)))
    }
    if a.kind == GOCONSTANT_STRING and b.kind == GOCONSTANT_STRING then {
        return Option.some(value: strings.compare(a.text, b.text))
    }
    if a.kind == GOCONSTANT_BOOL and b.kind == GOCONSTANT_BOOL then {
        if a.boolean_value == b.boolean_value then { return Option.some(value: 0) }
        if not a.boolean_value then { return Option.some(value: -1) }
        return Option.some(value: 1)
    }
    return Option.none
}

function goconstant_unary_op(op: string, value: GoConstant) -> GoConstant {
    let mutable r = goconstant_unknown()
    if op == "+" then { return value }
    if op == "-" then {
        if value.kind == GOCONSTANT_INT then {
            r.kind = GOCONSTANT_INT
            r.num = bigint.negate(value.num)
            r.text = bigint.to_string(r.num)
            return r
        }
        if value.kind == GOCONSTANT_FLOAT then {
            r.kind = GOCONSTANT_FLOAT
            r.num = bigint.negate(value.num)
            r.den = value.den
            return r
        }
        if value.kind == GOCONSTANT_COMPLEX then {
            r.kind = GOCONSTANT_COMPLEX
            r.re_num = bigint.negate(value.re_num)
            r.re_den = value.re_den
            r.im_num = bigint.negate(value.im_num)
            r.im_den = value.im_den
            return r
        }
        return goconstant_unknown()
    }
    if op == "!" and value.kind == GOCONSTANT_BOOL then {
        return goconstant_make_bool(not value.boolean_value)
    }
    return goconstant_unknown()
}

function goconstant_rat_add(an: BigInt, ad: BigInt, bn: BigInt, bd: BigInt) -> [BigInt] {
    return goconstant_reduce(bigint.add(bigint.mul(an, bd), bigint.mul(bn, ad)), bigint.mul(ad, bd))
}

function goconstant_binary_op(op: string, x: GoConstant, y: GoConstant) -> GoConstant {
    if x.kind == GOCONSTANT_INT and y.kind == GOCONSTANT_INT then {
        let mutable r = goconstant_unknown()
        if op == "+" then {
            r.kind = GOCONSTANT_INT
            r.num = bigint.add(x.num, y.num)
            return r
        }
        if op == "-" then {
            r.kind = GOCONSTANT_INT
            r.num = bigint.sub(x.num, y.num)
            return r
        }
        if op == "*" then {
            r.kind = GOCONSTANT_INT
            r.num = bigint.mul(x.num, y.num)
            return r
        }
        if op == "/" then {
            if bigint.is_zero(y.num) then { return goconstant_unknown() }
            let red = goconstant_reduce(x.num, y.num)
            if bigint.compare(red[1], bigint.from_integer(1)) == 0 then {
                r.kind = GOCONSTANT_INT
                r.num = red[0]
            } else {
                r.kind = GOCONSTANT_FLOAT
                r.num = red[0]
                r.den = red[1]
            }
            return r
        }
        if op == "%" then {
            r.kind = GOCONSTANT_INT
            r.num = bigint.mod(x.num, y.num)
            return r
        }
        if op == "<<" then {
            r.kind = GOCONSTANT_INT
            r.num = bigint.shift_left(x.num, bigint.to_integer(y.num))
            return r
        }
        if op == ">>" then {
            r.kind = GOCONSTANT_INT
            r.num = bigint.shift_right(x.num, bigint.to_integer(y.num))
            return r
        }
    }
    if (x.kind == GOCONSTANT_INT or x.kind == GOCONSTANT_FLOAT) and (y.kind == GOCONSTANT_INT or y.kind == GOCONSTANT_FLOAT) then {
        let mutable ad = x.den
        if x.kind == GOCONSTANT_INT then { ad = bigint.from_integer(1) }
        let mutable bd = y.den
        if y.kind == GOCONSTANT_INT then { bd = bigint.from_integer(1) }
        let mutable r = goconstant_unknown()
        r.kind = GOCONSTANT_FLOAT
        if op == "+" then {
            let v = goconstant_rat_add(x.num, ad, y.num, bd)
            r.num = v[0]; r.den = v[1]
            return r
        }
        if op == "-" then {
            let v = goconstant_rat_add(x.num, ad, bigint.negate(y.num), bd)
            r.num = v[0]; r.den = v[1]
            return r
        }
        if op == "*" then {
            let v = goconstant_reduce(bigint.mul(x.num, y.num), bigint.mul(ad, bd))
            r.num = v[0]; r.den = v[1]
            return r
        }
        if op == "/" then {
            if bigint.is_zero(y.num) then { return goconstant_unknown() }
            let v = goconstant_reduce(bigint.mul(x.num, bd), bigint.mul(ad, y.num))
            r.num = v[0]; r.den = v[1]
            return r
        }
    }
    if x.kind == GOCONSTANT_STRING and y.kind == GOCONSTANT_STRING and op == "+" then {
        return goconstant_make_string(x.text + y.text)
    }
    if x.kind == GOCONSTANT_BOOL and y.kind == GOCONSTANT_BOOL then {
        if op == "&&" then { return goconstant_make_bool(x.boolean_value and y.boolean_value) }
        if op == "||" then { return goconstant_make_bool(x.boolean_value or y.boolean_value) }
    }
    return goconstant_unknown()
}

function goconstant_shift(x: GoConstant, op: string, count: integer) -> GoConstant {
    let mutable r = goconstant_unknown()
    if x.kind != GOCONSTANT_INT then { return r }
    r.kind = GOCONSTANT_INT
    if op == "<<" then {
        r.num = bigint.shift_left(x.num, count)
    } else if op == ">>" then {
        r.num = bigint.shift_right(x.num, count)
    } else {
        return goconstant_unknown()
    }
    return r
}

function goconstant_bit_len(x: GoConstant) -> integer {
    if x.kind == GOCONSTANT_INT then { return bigint.bit_length(x.num) }
    if x.kind == GOCONSTANT_FLOAT then { return bigint.bit_length(x.num) }
    return 0
}

function goconstant_num(x: GoConstant) -> GoConstant {
    if x.kind == GOCONSTANT_INT or x.kind == GOCONSTANT_FLOAT then { return x }
    if x.kind == GOCONSTANT_COMPLEX then {
        let mutable r = goconstant_unknown()
        r.kind = GOCONSTANT_FLOAT
        r.num = x.re_num
        r.den = x.re_den
        return r
    }
    return goconstant_unknown()
}

function goconstant_denom(x: GoConstant) -> GoConstant {
    let mutable r = goconstant_unknown()
    r.kind = GOCONSTANT_INT
    if x.kind == GOCONSTANT_FLOAT then {
        r.num = x.den
    } else {
        r.num = bigint.from_integer(1)
    }
    return r
}

function goconstant_real(x: GoConstant) -> GoConstant {
    return goconstant_num(x)
}

function goconstant_imag(x: GoConstant) -> GoConstant {
    if x.kind == GOCONSTANT_COMPLEX then {
        let mutable r = goconstant_unknown()
        r.kind = GOCONSTANT_FLOAT
        r.num = x.im_num
        r.den = x.im_den
        return r
    }
    return goconstant_make_int64(0)
}

function goconstant_bool_val(x: GoConstant) -> Result<boolean, Error> {
    if x.kind == GOCONSTANT_BOOL then { return Result.ok(value: x.boolean_value) }
    return Result.error(problem: errors.new(kind: ErrorKind.invalid_input, message: "value is not a boolean"))
}

function goconstant_string_val(x: GoConstant) -> Result<string, Error> {
    if x.kind == GOCONSTANT_STRING then { return Result.ok(value: x.text) }
    return Result.error(problem: errors.new(kind: ErrorKind.invalid_input, message: "value is not a string"))
}

function goconstant_string_len(x: GoConstant) -> Result<integer, Error> {
    if x.kind == GOCONSTANT_STRING then { return Result.ok(value: x.text.length()) }
    return Result.error(problem: errors.new(kind: ErrorKind.invalid_input, message: "value is not a string"))
}

function goconstant_int64_val(x: GoConstant) -> Result<integer, Error> {
    if x.kind == GOCONSTANT_INT then {
        if not bigint.is_int64(x.num) then {
            return Result.error(problem: errors.new(kind: ErrorKind.out_of_range, message: "constant overflows int64"))
        }
        return Result.ok(value: bigint.to_integer(x.num))
    }
    if x.kind == GOCONSTANT_FLOAT and bigint.compare(x.den, bigint.from_integer(1)) == 0 then {
        if not bigint.is_int64(x.num) then {
            return Result.error(problem: errors.new(kind: ErrorKind.out_of_range, message: "constant overflows int64"))
        }
        return Result.ok(value: bigint.to_integer(x.num))
    }
    return Result.error(problem: errors.new(kind: ErrorKind.invalid_input, message: "value cannot be represented as an int64"))
}

function goconstant_uint64_val(x: GoConstant) -> Result<integer, Error> {
    if x.kind == GOCONSTANT_INT and not bigint.is_negative(x.num) then {
        if not bigint.is_uint64(x.num) then {
            return Result.error(problem: errors.new(kind: ErrorKind.out_of_range, message: "constant overflows uint64"))
        }
        return Result.ok(value: bigint.to_integer(x.num))
    }
    return Result.error(problem: errors.new(kind: ErrorKind.invalid_input, message: "value cannot be represented as a uint64"))
}

function goconstant_float64_val(x: GoConstant) -> Result<float, Error> {
    if x.kind == GOCONSTANT_INT then {
        return Result.ok(value: bigint.float64(x.num))
    }
    if x.kind == GOCONSTANT_FLOAT then {
        let d = bigint.float64(x.den)
        if d == 0.0 then {
            return Result.error(problem: errors.new(kind: ErrorKind.invalid_input, message: "constant division by zero"))
        }
        return Result.ok(value: bigint.float64(x.num) / d)
    }
    return Result.error(problem: errors.new(kind: ErrorKind.invalid_input, message: "value cannot be represented as a float64"))
}

function goconstant_float32_val(x: GoConstant) -> Result<float, Error> {
    return goconstant_float64_val(x)
}

function goconstant_make_from_literal(kind: integer, text: string, base: integer) -> Result<GoConstant, Error> {
    if kind == GOCONSTANT_INT then {
        let mutable digits = text
        let mutable actual_base = base
        let mutable negative = false
        let mutable i = 0
        let mutable cleaned = new_string_builder()
        while i < digits.length() {
            if digits[i] != '_' then { cleaned.append_char(digits[i]) }
            i += 1
        }
        digits = cleaned.to_string()
        if digits.length() > 0 and digits[0] == '+' then {
            digits = digits[from 1 until digits.length()]
        }
        if digits.length() > 0 and digits[0] == '-' then {
            negative = true
            digits = digits[from 1 until digits.length()]
        }
        if digits.length() >= 2 and digits[0] == '0' then {
            if digits[1] == 'x' or digits[1] == 'X' then {
                actual_base = 16
                digits = digits[from 2 until digits.length()]
            } else if digits[1] == 'b' or digits[1] == 'B' then {
                actual_base = 2
                digits = digits[from 2 until digits.length()]
            } else if digits[1] == 'o' or digits[1] == 'O' then {
                actual_base = 8
                digits = digits[from 2 until digits.length()]
            } else if base == 0 then {
                actual_base = 8
                digits = digits[from 1 until digits.length()]
            }
        }
        if actual_base == 0 then { actual_base = 10 }
        let parsed = bigint.parse_base(digits, actual_base)
        when parsed is {
            Result.ok(value: mag) => {
                let mutable r = goconstant_make_int64(0)
                if negative then {
                    r.num = bigint.negate(mag)
                } else {
                    r.num = mag
                }
                r.text = bigint.to_string(r.num)
                return Result.ok(value: r)
            }
            Result.error(problem: e) => {
                return Result.error(problem: errors.new(kind: ErrorKind.invalid_input, message: "invalid integer literal: " + text))
            }
        }
    }
    if kind == GOCONSTANT_FLOAT then {
        let mutable cleaned = new_string_builder()
        let mutable i = 0
        while i < text.length() {
            if text[i] != '_' then { cleaned.append_char(text[i]) }
            i += 1
        }
        return Result.ok(value: goconstant_parse_decimal(cleaned.to_string()))
    }
    if kind == GOCONSTANT_STRING then {
        return Result.ok(value: goconstant_make_string(text))
    }
    if kind == 6 then {
        // Char literal
        let s = goconstant_unquote(text)
        if s.length() != 1 then {
            return Result.error(problem: errors.new(kind: ErrorKind.invalid_input, message: "invalid rune literal"))
        }
        return Result.ok(value: goconstant_make_int64(s[0] as integer))
    }
    return Result.error(problem: errors.new(kind: ErrorKind.invalid_input, message: "unsupported literal kind"))
}

function goconstant_unquote(text: string) -> string {
    let length = text.length()
    if length < 2 then { return text }
    let mutable out = new_string_builder()
    let mutable i = 1
    while i < length - 1 {
        let ch = text[i]
        if ch == '\\' and i + 1 < length - 1 then {
            i += 1
            let esc = text[i]
            if esc == 'n' then { out.append_char('\n') }
            else if esc == 't' then { out.append_char('\t') }
            else if esc == 'r' then { out.append_char('\r') }
            else if esc == '\\' then { out.append_char('\\') }
            else if esc == '"' then { out.append_char('"') }
            else if esc == '\'' then { out.append_char('\'') }
            else { out.append_char(esc) }
        } else {
            out.append_char(ch)
        }
        i += 1
    }
    return out.to_string()
}

function goconstant_bytes(x: GoConstant) -> Result<Bytes, Error> {
    if x.kind != GOCONSTANT_INT then {
        return Result.error(problem: errors.new(kind: ErrorKind.invalid_input, message: "goconstant.bytes: value is not an Int"))
    }
    let magnitude = bigint.abs(x.num)
    if bigint.is_zero(magnitude) then {
        return Result.ok(value: bytes.new(0))
    }
    let be = bigint.bytes(magnitude)
    let out = bytes.new(0)
    let mutable i = bytes.length(be) - 1
    while i >= 0 {
        when bytes.get(be, i) is {
            Option.some(value: b) => { bytes.append(out, b) }
            Option.none => { }
        }
        i -= 1
    }
    return Result.ok(value: out)
}

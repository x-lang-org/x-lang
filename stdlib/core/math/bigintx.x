// X standard library: extended arbitrary-precision integer operations (module bigintx)
//
// Adds the remaining math/big.Int and math/big.Rat helper surface on top of
// the core bigint/bigrat modules: bitwise And/Or/Xor/AndNot/Not, SetBit,
// DivMod/Div/Mod, SetFrac, extended-Euclid Jacobi symbol, primality test
// (Miller-Rabin), byte/bit-string helpers, and text/JSON marshaling.

module bigintx

import bigint
import bigrat
import bytes
import errors
import gofmtx
import gorand
import strings

// Go math/big RoundingMode aliases (values match bigfloat rounding modes).
constant BIGINTX_TRUNC = 2
constant BIGINTX_FLOOR = 4
constant BIGINTX_ROUND = 0
constant BIGINTX_CEIL = 3

function bigintx_bits_of(x: BigInt) -> [integer] {
    let mutable out: [integer] = []
    let n = bigint.bit_length(x)
    let mag = bigint.abs(x)
    let mutable i = 0
    while i < n {
        if bigint.bit(mag, i) != 0 then {
            out.push(1)
        } else {
            out.push(0)
        }
        i += 1
    }
    // Magnitude bits (non-negative helper input); negative operands are
    // handled by two's-complement identities in the general operators below.
    return out
}

function bigintx_from_bits(bits: [integer]) -> BigInt {
    let mutable out = bigint.from_integer(0)
    let mutable i = 0
    while i < bits.length() {
        if bits[i] != 0 then {
            out = bigint.add(out, bigint.shift_left(bigint.from_integer(1), i))
        }
        i += 1
    }
    return out
}

function bigintx_not_value(x: BigInt) -> BigInt {
    // Two's-complement identity: ~x = -(x+1) for all integers.
    return bigint.negate(bigint.add(x, bigint.from_integer(1)))
}

function bigintx_and_nonneg(a: BigInt, b: BigInt) -> BigInt {
    let bits_a = bigintx_bits_of(a)
    let bits_b = bigintx_bits_of(b)
    let n = max_len(bits_a, bits_b)
    let mutable out: [integer] = []
    let mutable i = 0
    while i < n {
        let mutable a_bit = false
        let mutable b_bit = false
        if i < bits_a.length() then {
            a_bit = bits_a[i] != 0
        }
        if i < bits_b.length() then {
            b_bit = bits_b[i] != 0
        }
        if a_bit and b_bit then {
            out.push(1)
        } else {
            out.push(0)
        }
        i += 1
    }
    return bigintx_from_bits(out)
}

function bigintx_or_nonneg(a: BigInt, b: BigInt) -> BigInt {
    let bits_a = bigintx_bits_of(a)
    let bits_b = bigintx_bits_of(b)
    let n = max_len(bits_a, bits_b)
    let mutable out: [integer] = []
    let mutable i = 0
    while i < n {
        let mutable a_bit = false
        let mutable b_bit = false
        if i < bits_a.length() then {
            a_bit = bits_a[i] != 0
        }
        if i < bits_b.length() then {
            b_bit = bits_b[i] != 0
        }
        if a_bit or b_bit then {
            out.push(1)
        } else {
            out.push(0)
        }
        i += 1
    }
    return bigintx_from_bits(out)
}

function bigintx_xor_nonneg(a: BigInt, b: BigInt) -> BigInt {
    let bits_a = bigintx_bits_of(a)
    let bits_b = bigintx_bits_of(b)
    let n = max_len(bits_a, bits_b)
    let mutable out: [integer] = []
    let mutable i = 0
    while i < n {
        let mutable a_bit = false
        let mutable b_bit = false
        if i < bits_a.length() then {
            a_bit = bits_a[i] != 0
        }
        if i < bits_b.length() then {
            b_bit = bits_b[i] != 0
        }
        if (a_bit or b_bit) and not (a_bit and b_bit) then {
            out.push(1)
        } else {
            out.push(0)
        }
        i += 1
    }
    return bigintx_from_bits(out)
}

// Bitwise operations use Go math/big two's-complement semantics for negative
// values: ~x = -(x+1), and the general operators reduce to the non-negative
// bit loops above through De Morgan and complement identities.
function bigintx_and(a: BigInt, b: BigInt) -> BigInt {
    let a_neg = bigint.is_negative(a)
    let b_neg = bigint.is_negative(b)
    if a_neg and b_neg then {
        let m = bigintx_or_nonneg(bigintx_not_value(a), bigintx_not_value(b))
        return bigint.negate(bigint.add(m, bigint.from_integer(1)))
    }
    if a_neg then {
        let na = bigintx_not_value(a)
        let inter = bigintx_and_nonneg(na, b)
        return bigintx_xor_nonneg(b, inter)
    }
    if b_neg then {
        let nb = bigintx_not_value(b)
        let inter = bigintx_and_nonneg(a, nb)
        return bigintx_xor_nonneg(a, inter)
    }
    return bigintx_and_nonneg(a, b)
}

function bigintx_or(a: BigInt, b: BigInt) -> BigInt {
    let a_neg = bigint.is_negative(a)
    let b_neg = bigint.is_negative(b)
    if a_neg and b_neg then {
        let m = bigintx_and_nonneg(bigintx_not_value(a), bigintx_not_value(b))
        return bigint.negate(bigint.add(m, bigint.from_integer(1)))
    }
    if a_neg then {
        let na = bigintx_not_value(a)
        let m = bigintx_xor_nonneg(na, bigintx_and_nonneg(na, b))
        return bigint.negate(bigint.add(m, bigint.from_integer(1)))
    }
    if b_neg then {
        let nb = bigintx_not_value(b)
        let m = bigintx_xor_nonneg(nb, bigintx_and_nonneg(nb, a))
        return bigint.negate(bigint.add(m, bigint.from_integer(1)))
    }
    return bigintx_or_nonneg(a, b)
}

function bigintx_xor(a: BigInt, b: BigInt) -> BigInt {
    let a_neg = bigint.is_negative(a)
    let b_neg = bigint.is_negative(b)
    if a_neg and b_neg then {
        return bigintx_xor_nonneg(bigintx_not_value(a), bigintx_not_value(b))
    }
    if a_neg then {
        let m = bigintx_xor_nonneg(bigintx_not_value(a), b)
        return bigint.negate(bigint.add(m, bigint.from_integer(1)))
    }
    if b_neg then {
        let m = bigintx_xor_nonneg(bigintx_not_value(b), a)
        return bigint.negate(bigint.add(m, bigint.from_integer(1)))
    }
    return bigintx_xor_nonneg(a, b)
}

function bigintx_and_not(a: BigInt, b: BigInt) -> BigInt {
    return bigintx_and(a, bigintx_not_value(b))
}

function bigintx_not(a: BigInt) -> BigInt {
    return bigintx_not_value(a)
}

function max_len(a: [integer], b: [integer]) -> integer {
    if a.length() > b.length() then { return a.length() }
    return b.length()
}

function bigintx_set_bit(x: BigInt, i: integer, bit_value: integer) -> BigInt {
    let mag = bigint.abs(x)
    let mask = bigint.shift_left(bigint.from_integer(1), i)
    let mutable result = bigint.from_integer(0)
    let dm = bigint.divmod(mag, bigint.shift_left(bigint.from_integer(1), i + 1))
    let q = dm.quotient
    let rem = dm.remainder
    let low = bigint.mod(rem, mask)
    let mutable new_low = low
    if bit_value == 0 then {
        new_low = low
    } else {
        new_low = bigint.add(low, mask)
    }
    result = bigint.add(bigint.mul(q, bigint.shift_left(bigint.from_integer(1), i + 1)), new_low)
    if bigint.is_negative(x) then { result = bigint.negate(result) }
    return result
}

function bigintx_divmod(a: BigInt, b: BigInt) -> (BigInt, BigInt) {
    let dm = bigint.divmod(a, b)
    return (dm.quotient, dm.remainder)
}

function bigintx_probably_prime(x: BigInt, n: integer = 20) -> boolean {
    let mag = bigint.abs(x)
    let two = bigint.from_integer(2)
    if bigint.compare(mag, two) < 0 then { return false }
    if bigint.compare(mag, two) == 0 then { return true }
    let one = bigint.from_integer(1)
    if bigint.is_even(mag) then { return false }
    // trial division for small primes
    let small = [3, 5, 7, 11, 13, 17, 19, 23, 29, 31, 37, 41, 43, 47]
    let mutable i = 0
    while i < small.length() {
        let p = bigint.from_integer(small[i])
        if bigint.compare(mag, p) == 0 then { return true }
        if bigint.is_zero(bigint.mod(mag, p)) then { return false }
        i += 1
    }
    // Miller-Rabin test with small-prime bases cycled for n rounds.
    // Decompose mag - 1 = d * 2^s with d odd.
    let n_minus_one = bigint.sub(mag, one)
    let mutable d = n_minus_one
    let mutable s = 0
    while bigint.is_even(d) {
        d = bigint.div(d, two)
        s += 1
    }
    let bases = [2, 3, 5, 7, 11, 13, 17, 19, 23, 29, 31, 37, 41, 43, 47]
    let mutable rounds = n
    if rounds < 1 then { rounds = 1 }
    let mutable round = 0
    while round < rounds {
        let base_value = bases[round % bases.length()]
        let base = bigint.mod(bigint.from_integer(base_value), mag)
        if not bigint.is_zero(base) then {
            let mutable y = bigint.pow_mod(base, d, mag)
            if bigint.compare(y, one) != 0 and bigint.compare(y, n_minus_one) != 0 then {
                let mutable witness = true
                let mutable j = 1
                while j < s and witness {
                    y = bigint.mod(bigint.mul(y, y), mag)
                    if bigint.compare(y, n_minus_one) == 0 then {
                        witness = false
                    }
                    j += 1
                }
                if witness then { return false }
            }
        }
        round += 1
    }
    return true
}

function bigintx_jacobi(a: BigInt, n: BigInt) -> integer {
    // Jacobi symbol (a/n) for odd positive n, iterative algorithm
    let mutable aa = bigint.mod(a, n)
    let mutable nn = n
    let mutable result = 1
    let one = bigint.from_integer(1)
    let two = bigint.from_integer(2)
    let four = bigint.from_integer(4)
    let eight = bigint.from_integer(8)
    while bigint.compare(aa, bigint.from_integer(0)) != 0 {
        while bigint.is_even(aa) {
            aa = bigint.div(aa, two)
            let n_mod8 = bigint.mod(nn, eight)
            if bigint.compare(n_mod8, bigint.from_integer(3)) == 0 or bigint.compare(n_mod8, bigint.from_integer(5)) == 0 then {
                result = -result
            }
        }
        let swapped = nn
        nn = aa
        aa = swapped
        if bigint.compare(bigint.mod(nn, four), bigint.from_integer(3)) == 0 and bigint.compare(bigint.mod(aa, four), bigint.from_integer(3)) == 0 then {
            result = -result
        }
        aa = bigint.mod(aa, nn)
    }
    if bigint.compare(nn, one) == 0 then { return result }
    return 0
}

function bigintx_set_frac(num: BigInt, den: BigInt) -> Rat {
    return bigrat.new(num, den)
}

function bigintx_rat_set_frac(r: Rat, num: BigInt, den: BigInt) -> Rat {
    return bigrat.new(num, den)
}

function bigintx_text(x: BigInt, base: integer = 10, uppercase: boolean = false) -> string {
    let result = bigint.to_string_base(x, base, uppercase)
    when result is {
        Result.ok(value: s) => { return s }
        Result.error(problem: e) => { return bigint.to_string(x) }
    }
}

function bigintx_marshal_text(x: BigInt) -> string {
    return bigint.to_string(x)
}

function bigintx_unmarshal_text(text: string) -> Result<BigInt, Error> {
    let mutable s = strings.trim(text)
    if s.length() == 0 then {
        return Result.error(problem: errors.new(kind: ErrorKind.invalid_input, message: "bigintx.unmarshal_text: empty input"))
    }
    let mutable base = 10
    let mutable neg = false
    if s[0] == '-' then {
        neg = true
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
        Result.ok(value: v) => {
            if neg then { return Result.ok(value: bigint.negate(v)) }
            return Result.ok(value: v)
        }
        Result.error(problem: e) => { return Result.error(problem: errors.new(kind: ErrorKind.invalid_input, message: "bigintx.unmarshal_text: invalid integer")) }
    }
}

function bigintx_fill_bytes(x: BigInt, buf: Bytes) -> Bytes {
    let bytes = bigint.bytes(x)
    let length = bytes_length(buf)
    let src_len = bytes_length(bytes)
    let mutable i = 0
    while i < length {
        let src_index = src_len - length + i
        if src_index >= 0 and src_index < src_len then {
            bytes_set(buf, i, bytes_at(bytes, src_index))
        } else {
            bytes_set(buf, i, 0)
        }
        i += 1
    }
    return buf
}

function bigintx_parse_literal(text: string) -> Result<BigInt, Error> {
    return bigintx_unmarshal_text(text)
}

function bigintx_int_from_string(text: string) -> Option<BigInt> {
    when bigintx_unmarshal_text(text) is {
        Result.ok(value: v) => { return Option.some(value: v) }
        Result.error(problem: e) => { return Option.none }
    }
}

function bigintx_sign(x: BigInt) -> integer {
    return bigint.sign(x)
}

function bigintx_mod_sqrt(x: BigInt, p: BigInt) -> (BigInt, BigInt) {
    // Square root of x modulo an odd prime p, matching Go's big.Int.ModSqrt
    // (3 mod 4 shortcut, Atkin 5 mod 8 shortcut, Tonelli-Shanks otherwise).
    // Returns (root, root), or (0, 0) when no square root exists.
    let zero = bigint.from_integer(0)
    let one = bigint.from_integer(1)
    let two = bigint.from_integer(2)
    let four = bigint.from_integer(4)
    let eight = bigint.from_integer(8)
    if bigint.sign(p) <= 0 or bigint.compare(p, two) <= 0 or bigint.is_even(p) then {
        return (zero, zero)
    }
    let reduced = bigint.nonnegative_remainder(x, p)
    let legendre = bigintx_jacobi(reduced, p)
    if legendre != 1 then {
        return (zero, zero)
    }
    if bigint.compare(bigint.mod(p, four), bigint.from_integer(3)) == 0 then {
        let exponent = bigint.shift_right(bigint.add(p, one), 2)
        let root = bigint.pow_mod(reduced, exponent, p)
        return (root, root)
    }
    if bigint.compare(bigint.mod(p, eight), bigint.from_integer(5)) == 0 then {
        let exponent = bigint.shift_right(p, 3)
        let tx = bigint.mod(bigint.mul(reduced, two), p)
        let alpha = bigint.pow_mod(tx, exponent, p)
        let mutable beta = bigint.mod(bigint.mul(alpha, alpha), p)
        beta = bigint.mod(bigint.mul(beta, tx), p)
        beta = bigint.mod(bigint.mul(bigint.sub(beta, one), reduced), p)
        let root = bigint.mod(bigint.mul(beta, alpha), p)
        return (root, root)
    }
    // Tonelli-Shanks for the remaining odd primes.
    let pm1 = bigint.sub(p, one)
    let e = bigint.trailing_zero_bits(pm1)
    let s = bigint.shift_right(pm1, e)
    let mutable n = two
    let mutable symbol = bigintx_jacobi(n, p)
    let mutable search = 0
    while symbol != -1 and search < 4096 {
        n = bigint.add(n, one)
        symbol = bigintx_jacobi(n, p)
        search += 1
    }
    if symbol != -1 then {
        return (zero, zero)
    }
    let y_exponent = bigint.shift_right(bigint.add(s, one), 1)
    let mutable y = bigint.pow_mod(reduced, y_exponent, p)
    let mutable b = bigint.pow_mod(reduced, s, p)
    let mutable g = bigint.pow_mod(n, s, p)
    let mutable r = e
    let mutable steps = 0
    while steps <= e {
        let mutable t = b
        let mutable m = 0
        while bigint.compare(t, one) != 0 and m <= e {
            t = bigint.mod(bigint.mul(t, t), p)
            m += 1
        }
        if bigint.compare(t, one) != 0 then {
            return (zero, zero)
        }
        if m == 0 then {
            return (y, y)
        }
        if m > r then {
            return (zero, zero)
        }
        let factor = bigint.pow_mod(g, bigint.shift_left(one, r - m - 1), p)
        g = bigint.mod(bigint.mul(factor, factor), p)
        y = bigint.mod(bigint.mul(y, factor), p)
        b = bigint.mod(bigint.mul(b, g), p)
        r = m
        steps += 1
    }
    return (zero, zero)
}

function bigintx_round(limit: integer) -> integer {
    return limit
}

// --- Go math/big.Int compatibility helpers (Euclidean division, Exp, GCD) ---

record BigIntGCD {
    g: BigInt,
    x: BigInt,
    y: BigInt,
}

function bigintx_euclid_divmod(a: BigInt, b: BigInt) -> (BigInt, BigInt) {
    let dm = bigint.divmod(a, b)
    let mutable q = dm.quotient
    let mutable r = dm.remainder
    if bigint.is_negative(r) then {
        if bigint.is_negative(b) then {
            q = bigint.add(q, bigint.from_integer(1))
        } else {
            q = bigint.sub(q, bigint.from_integer(1))
        }
        r = bigint.add(r, bigint.abs(b))
    }
    return (q, r)
}

function bigintx_euclid_div(a: BigInt, b: BigInt) -> BigInt {
    let (q, r) = bigintx_euclid_divmod(a, b)
    return q
}

function bigintx_euclid_mod(a: BigInt, b: BigInt) -> BigInt {
    let (q, r) = bigintx_euclid_divmod(a, b)
    return r
}

function bigintx_rem(a: BigInt, b: BigInt) -> BigInt {
    let dm = bigint.divmod(a, b)
    return dm.remainder
}

function bigintx_pow_bigint(x: BigInt, y: BigInt) -> BigInt {
    let mutable result = bigint.from_integer(1)
    let mutable base = bigint.copy(x)
    let mutable e = bigint.copy(y)
    let two = bigint.from_integer(2)
    while not bigint.is_zero(e) {
        if bigint.is_odd(e) then {
            result = bigint.mul(result, base)
        }
        e = bigint.div(e, two)
        if not bigint.is_zero(e) then {
            base = bigint.mul(base, base)
        }
    }
    return result
}

function bigintx_exp(x: BigInt, y: BigInt, m: Option<BigInt>) -> Option<BigInt> {
    let mutable has_mod = false
    let mutable modulus = bigint.from_integer(0)
    when m is {
        Option.some(value: mv) => { has_mod = true; modulus = mv }
        Option.none => { }
    }
    if not has_mod or bigint.is_zero(modulus) then {
        if bigint.is_negative(y) then { return Option.none }
        return Option.some(value: bigintx_pow_bigint(x, y))
    }
    let negative_modulus = bigint.is_negative(modulus)
    modulus = bigint.abs(modulus)
    if bigint.compare(modulus, bigint.from_integer(1)) == 0 then {
        return Option.some(value: bigint.from_integer(0))
    }
    let mutable base = x
    let mutable exponent = y
    if bigint.is_negative(exponent) then {
        let inverse = bigint.mod_inverse(base, modulus)
        when inverse is {
            Result.ok(value: inv) => { base = inv }
            Result.error(problem: e) => { return Option.none }
        }
        exponent = bigint.negate(exponent)
    }
    let mutable result = bigint.pow_mod(base, exponent, modulus)
    if negative_modulus and bigint.is_odd(exponent) and not bigint.is_zero(result) then {
        result = bigint.sub(modulus, result)
    }
    return Option.some(value: result)
}

function bigintx_gcd_ext(a: BigInt, b: BigInt) -> BigIntGCD {
    let mutable old_r = bigint.abs(a)
    let mutable r = bigint.abs(b)
    let mutable old_s = bigint.from_integer(1)
    let mutable s = bigint.from_integer(0)
    let mutable old_t = bigint.from_integer(0)
    let mutable t = bigint.from_integer(1)
    while not bigint.is_zero(r) {
        let dm = bigint.divmod(old_r, r)
        let q = dm.quotient
        let nr = dm.remainder
        old_r = r
        r = nr
        let ns = bigint.sub(old_s, bigint.mul(q, s))
        old_s = s
        s = ns
        let nt = bigint.sub(old_t, bigint.mul(q, t))
        old_t = t
        t = nt
    }
    if bigint.is_negative(a) then { old_s = bigint.negate(old_s) }
    if bigint.is_negative(b) then { old_t = bigint.negate(old_t) }
    return BigIntGCD(g: old_r, x: old_s, y: old_t)
}

function bigintx_append(dst: [integer], x: BigInt, base: integer = 10) -> [integer] {
    let s = bigintx_text(x, base, false)
    let mutable out = dst
    let mutable i = 0
    while i < s.length() {
        out.push(s[i] as integer)
        i += 1
    }
    return out
}

function bigintx_append_text(dst: [integer], x: BigInt) -> [integer] {
    return bigintx_append(dst, x, 10)
}

function bigintx_set(x: BigInt) -> BigInt {
    return bigint.copy(x)
}

function bigintx_set_int64(x: integer) -> BigInt {
    return bigint.from_integer(x)
}

// --- Go math/big.Int GobEncode/GobDecode/Rand/Scan ---

// bigintx_gob_encode encodes x in the bigintx gob wire form: one sign byte
// (0 non-negative, 1 negative) followed by the big-endian magnitude bytes.
// Zero encodes as the single byte [0].
function bigintx_gob_encode(x: BigInt) -> Bytes {
    let out = bytes.new()
    let mutable sign_byte = 0
    if bigint.sign(x) < 0 then { sign_byte = 1 }
    bytes.append(out, sign_byte)
    let magnitude = bigint.bytes(bigint.abs(x))
    bytes.append_bytes(out, magnitude)
    return out
}

// bigintx_gob_decode decodes the gob representation produced by GobEncode.
// The first byte must be a 0/1 sign byte; one-byte encodings are valid only
// for the canonical zero encoding [0]; negative zero is rejected.
function bigintx_gob_decode(data: Bytes) -> Result<BigInt, Error> {
    let n = bytes.length(data)
    if n == 0 then {
        return Result.error(problem: errors.new(kind: ErrorKind.invalid_input, message: "math/big: cannot unmarshal an empty string into a *big.Int"))
    }
    let first = bytes.at(data, 0) & 255
    if first != 0 and first != 1 then {
        return Result.error(problem: errors.new(kind: ErrorKind.invalid_data, message: "math/big: invalid gob sign byte"))
    }
    if n == 1 then {
        if first == 0 then {
            return Result.ok(value: bigint.from_integer(0))
        }
        return Result.error(problem: errors.new(kind: ErrorKind.invalid_data, message: "math/big: negative zero gob encoding"))
    }
    let magnitude_bytes = bytes.slice(data, 1, n)
    let magnitude = bigint.set_bytes(magnitude_bytes)
    if first == 1 then {
        if bigint.sign(magnitude) == 0 then {
            return Result.error(problem: errors.new(kind: ErrorKind.invalid_data, message: "math/big: negative zero gob encoding"))
        }
        return Result.ok(value: bigint.negate(magnitude))
    }
    return Result.ok(value: magnitude)
}

// bigintx_rand returns a uniform random integer in [0, n) drawn from r,
// matching math/big.Int.Rand while returning an explicit error for n <= 0.
function bigintx_rand(mutable r: GoRand, n: BigInt) -> Result<BigInt, Error> {
    if bigint.sign(n) <= 0 then {
        return Result.error(problem: errors.new(kind: ErrorKind.invalid_input, message: "bigintx.rand: argument must be positive"))
    }
    let bits = bigint.bit_length(n)
    let byte_len = (bits + 7) / 8
    if byte_len <= 0 then {
        return Result.ok(value: bigint.from_integer(0))
    }
    let top_bits = bits % 8
    let mutable looping = true
    let mutable answer = bigint.from_integer(0)
    while looping {
        let buf = bytes.new()
        let mutable i = 0
        while i < byte_len {
            let raw = gorand.rand_uint32(r)
            let mutable value = raw & 255
            if i == 0 and top_bits != 0 then {
                let mask = (1 << top_bits) - 1
                value = value & mask
            }
            bytes.append(buf, value)
            i += 1
        }
        let candidate = bigint.set_bytes(buf)
        if bigint.compare(candidate, n) < 0 then {
            answer = candidate
            looping = false
        }
    }
    return Result.ok(value: answer)
}

function bigintx_scan_digit_valid(code: integer, base: integer) -> boolean {
    let mutable value = -1
    if code >= 48 and code <= 57 then {
        value = code - 48
    } else if code >= 97 and code <= 122 then {
        value = code - 87
    } else if code >= 65 and code <= 90 then {
        value = code - 55
    }
    return value >= 0 and value < base
}

function bigintx_scan_clean_digits(digits: string) -> Result<string, Error> {
    if digits.length() == 0 then {
        return Result.error(problem: errors.new(kind: ErrorKind.invalid_input, message: "Int.Scan: invalid syntax"))
    }
    let mutable out = ""
    let mutable i = 0
    while i < digits.length() {
        let c = digits[i]
        if c == '_' then {
            if i == 0 or i == digits.length() - 1 then {
                return Result.error(problem: errors.new(kind: ErrorKind.invalid_input, message: "Int.Scan: invalid underscore"))
            }
            if digits[i - 1] == '_' or digits[i + 1] == '_' then {
                return Result.error(problem: errors.new(kind: ErrorKind.invalid_input, message: "Int.Scan: invalid underscore"))
            }
        } else {
            out = out + (c as string)
        }
        i += 1
    }
    if out.length() == 0 then {
        return Result.error(problem: errors.new(kind: ErrorKind.invalid_input, message: "Int.Scan: invalid syntax"))
    }
    return Result.ok(value: out)
}

// bigintx_scan implements the fmt.Scanner side of math/big.Int:
// it skips leading whitespace, honors the verb ch ('b','o','d','x','X','s','v'),
// consumes an optional sign and base prefix (with optional underscores), and
// parses the result through bigint.parse_base.
function bigintx_scan(state: GoFmtScanState, ch: integer) -> Result<BigInt, Error> {
    let mutable base = 0
    if ch == 98 then { base = 2 }
    else if ch == 111 then { base = 8 }
    else if ch == 100 then { base = 10 }
    else if ch == 120 or ch == 88 then { base = 16 }
    else if ch == 115 or ch == 118 then { base = 0 }
    else {
        return Result.error(problem: errors.new(kind: ErrorKind.invalid_input, message: "Int.Scan: invalid verb"))
    }
    let mutable s = state
    gofmtx.scan_state_skip_space(s)
    let mutable negative = false
    let first_rune = gofmtx.scan_state_read_rune(s)
    let mutable c1 = -1
    let mutable have_c1 = false
    when first_rune is {
        Option.some(value: code) => {
            if code == 45 then {
                negative = true
                let r2 = gofmtx.scan_state_read_rune(s)
                when r2 is {
                    Option.some(value: c) => { c1 = c; have_c1 = true }
                    Option.none => { }
                }
            } else if code == 43 then {
                let r2 = gofmtx.scan_state_read_rune(s)
                when r2 is {
                    Option.some(value: c) => { c1 = c; have_c1 = true }
                    Option.none => { }
                }
            } else {
                c1 = code
                have_c1 = true
            }
        }
        Option.none => { }
    }
    if not have_c1 then {
        return Result.error(problem: errors.new(kind: ErrorKind.invalid_input, message: "Int.Scan: unexpected EOF"))
    }
    let mutable digits = ""
    let mutable effective_base = base
    if c1 == 48 then {
        let next_rune = gofmtx.scan_state_read_rune(s)
        let mutable next_code = -1
        let mutable has_next = false
        when next_rune is {
            Option.some(value: code) => { next_code = code; has_next = true }
            Option.none => { }
        }
        let mutable consumed_prefix = false
        if has_next then {
            if (next_code == 120 or next_code == 88) and (base == 0 or base == 16) then {
                effective_base = 16
                consumed_prefix = true
            } else if (next_code == 98 or next_code == 66) and (base == 0 or base == 2) then {
                effective_base = 2
                consumed_prefix = true
            } else if (next_code == 111 or next_code == 79) and (base == 0 or base == 8) then {
                effective_base = 8
                consumed_prefix = true
            }
        }
        if consumed_prefix then {
            // prefix consumed, digits start after it
        } else {
            digits = "0"
            if effective_base == 0 then { effective_base = 10 }
            if has_next then {
                gofmtx.scan_state_unread_rune(s)
            }
        }
    } else {
        if effective_base == 0 then { effective_base = 10 }
        gofmtx.scan_state_unread_rune(s)
    }
    let mutable reading = true
    while reading {
        let r = gofmtx.scan_state_read_rune(s)
        when r is {
            Option.none => { reading = false }
            Option.some(value: code) => {
                if code == 95 then {
                    if digits.length() == 0 then {
                        gofmtx.scan_state_unread_rune(s)
                        reading = false
                    } else {
                        digits = digits + "_"
                    }
                } else if bigintx_scan_digit_valid(code, effective_base) then {
                    digits = digits + ((code as character) as string)
                } else {
                    gofmtx.scan_state_unread_rune(s)
                    reading = false
                }
            }
        }
    }
    let cleaned = bigintx_scan_clean_digits(digits)
    let mutable clean_text = ""
    when cleaned is {
        Result.ok(value: t) => { clean_text = t }
        Result.error(problem: e) => { return Result.error(problem: e) }
    }
    let parsed = bigint.parse_base(clean_text, effective_base)
    when parsed is {
        Result.ok(value: v) => {
            if negative and bigint.sign(v) != 0 then {
                return Result.ok(value: bigint.negate(v))
            }
            return Result.ok(value: v)
        }
        Result.error(problem: e) => {
            return Result.error(problem: errors.new(kind: ErrorKind.invalid_input, message: "Int.Scan: invalid syntax"))
        }
    }
}

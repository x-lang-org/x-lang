// Copyright 2009 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.
// This file implements signed multi-precision integers.

// Translated from go1.27.5 src/math/big/int.go
module big

import fmt
import io
import math.rand
import strings
import unsafe as _

// An Int represents a signed multi-precision integer.
// The zero value for an Int represents the value 0.
// Operations always take pointer arguments (*Int) rather
// than Int values, and each unique Int value requires
// its own unique *Int pointer. To "copy" an Int value,
// an existing (or newly allocated) Int must be set to
// a new value using the `Int.set` method; shallow copies
// of Ints are not supported and may lead to errors.
// Note that methods may leak the Int's value through timing side-channels.
// Because of this and because of the scope and complexity of the
// implementation, Int is not well-suited to implement cryptographic operations.
// The standard library avoids exposing non-trivial Int methods to
// attacker-controlled inputs and the determination of whether a bug in math/big
// is considered a security vulnerability might depend on the impact on the
// standard library.
export struct Int {
    neg_field: boolean,
    abs_field: Nat,
}

//go:linkname int_one math/big.intOne
let int_one = &Int { neg_field: false, abs_field: nat_one }

// Int.sign returns:
// - -1 if x < 0;
// - 0 if x == 0;
// - +1 if x > 0.
export function (x: &Int).sign() -> integer {
    if x.abs_field.length() == 0 {
        return 0
    }
    if x.neg_field {
        return -1
    }
    return 1
}

// Int.set_int64 sets z to x and returns z.
export function (mutable z: &Int).set_int64(mutable x: int64) -> &Int {
    let mutable neg = false
    if x < 0 {
        neg = true
        x = -x
    }
    z.abs_field = z.abs_field.set_uint64(x as uint64)
    z.neg_field = neg
    return z
}

// Int.set_uint64 sets z to x and returns z.
export function (mutable z: &Int).set_uint64(x: uint64) -> &Int {
    z.abs_field = z.abs_field.set_uint64(x)
    z.neg_field = false
    return z
}

//go:linkname new_int math/big.NewInt
// new_int allocates and returns a new `Int` set to x.
export function new_int(x: int64) -> &Int {
    let mutable u = x as uint64
    if x < 0 {
        u = -u
    }
    let mutable abs: [Word] = nil
    if x == 0 {
    } else if W == 32 and u >> 32 != 0 {
        abs = [u as Word, (u >> 32) as Word]
    } else {
        abs = [u as Word]
    }
    return &Int { neg_field: x < 0, abs_field: abs }
}

// Int.set sets z to x and returns z.
export function (mutable z: &Int).set(x: &Int) -> &Int {
    if z != x {
        z.abs_field = z.abs_field.set(x.abs_field)
        z.neg_field = x.neg_field
    }
    return z
}

// Int.bits provides raw (unchecked but fast) access to x by returning its
// absolute value as a little-endian `Word` slice. The result and x share
// the same underlying array.
// Bits is intended to support implementation of missing low-level `Int`
// functionality outside this package; it should be avoided otherwise.
export function (x: &Int).bits() -> [Word] {
    return x.abs_field
}

// Int.set_bits provides raw (unchecked but fast) access to z by setting its
// value to abs, interpreted as a little-endian `Word` slice, and returning
// z. The result and abs share the same underlying array.
// SetBits is intended to support implementation of missing low-level `Int`
// functionality outside this package; it should be avoided otherwise.
export function (mutable z: &Int).set_bits(abs: [Word]) -> &Int {
    z.abs_field = (abs as Nat).norm()
    z.neg_field = false
    return z
}

// Int.abs sets z to |x| (the absolute value of x) and returns z.
export function (mutable z: &Int).abs(x: &Int) -> &Int {
    z.set(x)
    z.neg_field = false
    return z
}

// Int.neg sets z to -x and returns z.
export function (mutable z: &Int).neg(x: &Int) -> &Int {
    z.set(x)
    z.neg_field = z.abs_field.length() > 0 and not z.neg_field
    return z
}

// Int.add sets z to the sum x+y and returns z.
export function (mutable z: &Int).add(x: &Int, y: &Int) -> &Int {
    let mutable neg = x.neg_field
    if x.neg_field == y.neg_field {
        z.abs_field = z.abs_field.add(x.abs_field, y.abs_field)
    } else {
        if x.abs_field.cmp(y.abs_field) >= 0 {
            z.abs_field = z.abs_field.sub(x.abs_field, y.abs_field)
        } else {
            neg = not neg
            z.abs_field = z.abs_field.sub(y.abs_field, x.abs_field)
        }
    }
    z.neg_field = z.abs_field.length() > 0 and neg
    return z
}

// Int.sub sets z to the difference x-y and returns z.
export function (mutable z: &Int).sub(x: &Int, y: &Int) -> &Int {
    let mutable neg = x.neg_field
    if x.neg_field != y.neg_field {
        z.abs_field = z.abs_field.add(x.abs_field, y.abs_field)
    } else {
        if x.abs_field.cmp(y.abs_field) >= 0 {
            z.abs_field = z.abs_field.sub(x.abs_field, y.abs_field)
        } else {
            neg = not neg
            z.abs_field = z.abs_field.sub(y.abs_field, x.abs_field)
        }
    }
    z.neg_field = z.abs_field.length() > 0 and neg
    return z
}

// Int.mul sets z to the product x*y and returns z.
export function (mutable z: &Int).mul(x: &Int, y: &Int) -> &Int {
    z.mul_inner(nil, x, y)
    return z
}

// Int.mul_inner is like Mul but takes an explicit stack to use, for internal use.
// It does not return a *Int because doing so makes the stack-allocated Ints
// used in natmul.go escape to the heap (even though the result is unused).
function (mutable z: &Int).mul_inner(stk: &Stack, x: &Int, y: &Int) {
    if x == y {
        z.abs_field = z.abs_field.sqr(stk, x.abs_field)
        z.neg_field = false
        return
    }
    z.abs_field = z.abs_field.mul(stk, x.abs_field, y.abs_field)
    z.neg_field = z.abs_field.length() > 0 and x.neg_field != y.neg_field
}

// Int.mul_range sets z to the product of all integers
// in the range [a, b] inclusively and returns z.
// If a > b (empty range), the result is 1.
export function (mutable z: &Int).mul_range(mutable a: int64, mutable b: int64) -> &Int {
    when {
        a > b => {
            return z.set_int64(1)
        }
        a <= 0 and b >= 0 => {
            return z.set_int64(0)
        }
    }
    let mutable neg = false
    if a < 0 {
        neg = (b - a) & 1 == 0
        (a, b) = (-b, -a)
    }
    z.abs_field = z.abs_field.mul_range(nil, a as uint64, b as uint64)
    z.neg_field = neg
    return z
}

// Int.binomial sets z to the binomial coefficient C(n, k) and returns z.
export function (mutable z: &Int).binomial(n: int64, mutable k: int64) -> &Int {
    if k > n or k < 0 {
        return z.set_int64(0)
    }
    if k > n - k {
        k = n - k
    }
    let mutable n_1 = Int {}
    let mutable k_1 = Int {}
    let mutable i = Int {}
    let mutable t = Int {}
    n_1.set_int64(n)
    k_1.set_int64(k)
    z.set(int_one)
    while i.cmp(&k_1) < 0 {
        z.mul(z, t.sub(&n_1, &i))
        i.add(&i, int_one)
        z.quo(z, &i)
    }
    return z
}

// Int.quo sets z to the quotient x/y for y != 0 and returns z.
// If y == 0, a division-by-zero run-time panic occurs.
// Quo implements truncated division (like Go); see `Int.quo_rem` for more details.
export function (mutable z: &Int).quo(x: &Int, y: &Int) -> &Int {
    (z.abs_field, _) = z.abs_field.div(nil, nil, x.abs_field, y.abs_field)
    z.neg_field = z.abs_field.length() > 0 and x.neg_field != y.neg_field
    return z
}

// Int.rem sets z to the remainder x%y for y != 0 and returns z.
// If y == 0, a division-by-zero run-time panic occurs.
// Rem implements truncated modulus (like Go); see `Int.quo_rem` for more details.
export function (mutable z: &Int).rem(x: &Int, y: &Int) -> &Int {
    (_, z.abs_field) = (nil as Nat).div(nil, z.abs_field, x.abs_field, y.abs_field)
    z.neg_field = z.abs_field.length() > 0 and x.neg_field
    return z
}

// Int.quo_rem sets z to the quotient x/y and r to the remainder x%y
// and returns the pair (z, r) for y != 0.
// If y == 0, a division-by-zero run-time panic occurs.
// QuoRem implements T-division and modulus (like Go):
// q = x/y      with the result truncated to zero
// r = x - y*q
// (See Daan Leijen, “Division and Modulus for Computer Scientists”.)
// See `Int.div_mod` for Euclidean division and modulus (unlike Go).
export function (mutable z: &Int).quo_rem(x: &Int, y: &Int, mutable r: &Int) -> (&Int, &Int) {
    (z.abs_field, r.abs_field) = z.abs_field.div(nil, r.abs_field, x.abs_field, y.abs_field)
    (z.neg_field, r.neg_field) = (z.abs_field.length() > 0 and x.neg_field != y.neg_field, r.abs_field.length() > 0 and x.neg_field)
    return (z, r)
}

// Int.div sets z to the quotient x/y for y != 0 and returns z.
// If y == 0, a division-by-zero run-time panic occurs.
// Div implements Euclidean division (unlike Go); see `Int.div_mod` for more details.
export function (mutable z: &Int).div(x: &Int, y: &Int) -> &Int {
    let y_neg = y.neg_field
    let mutable r = Int {}
    z.quo_rem(x, y, &r)
    if r.neg_field {
        if y_neg {
            z.add(z, int_one)
        } else {
            z.sub(z, int_one)
        }
    }
    return z
}

// Int.mod sets z to the modulus x%y for y != 0 and returns z.
// If y == 0, a division-by-zero run-time panic occurs.
// Mod implements Euclidean modulus (unlike Go); see `Int.div_mod` for more details.
export function (mutable z: &Int).mod(x: &Int, y: &Int) -> &Int {
    let mutable y0 = y
    if z == y or alias(z.abs_field, y.abs_field) {
        y0 = (&Int {}).set(y)
    }
    let mutable q = Int {}
    q.quo_rem(x, y, z)
    if z.neg_field {
        if y0.neg_field {
            z.sub(z, y0)
        } else {
            z.add(z, y0)
        }
    }
    return z
}

// Int.div_mod sets z to the quotient x div y and m to the modulus x mod y
// and returns the pair (z, m) for y != 0.
// If y == 0, a division-by-zero run-time panic occurs.
// DivMod implements Euclidean division and modulus (unlike Go):
// q = x div y  such that
// m = x - y*q  with 0 <= m < |y|
// (See Raymond T. Boute, “The Euclidean definition of the functions
// div and mod”. ACM Transactions on Programming Languages and
// Systems (TOPLAS), 14(2):127-144, New York, NY, USA, 4/1992.
// ACM press.)
// See `Int.quo_rem` for T-division and modulus (like Go).
export function (mutable z: &Int).div_mod(x: &Int, y: &Int, mutable m: &Int) -> (&Int, &Int) {
    let mutable y0 = y
    if z == y or alias(z.abs_field, y.abs_field) {
        y0 = (&Int {}).set(y)
    }
    z.quo_rem(x, y, m)
    if m.neg_field {
        if y0.neg_field {
            z.add(z, int_one)
            m.sub(m, y0)
        } else {
            z.sub(z, int_one)
            m.add(m, y0)
        }
    }
    return (z, m)
}

export const TRUNC = TO_ZERO

export const FLOOR = TO_NEGATIVE_INF

export const ROUND = TO_NEAREST_EVEN

export const CEIL = TO_POSITIVE_INF

// Int.divide computes the integer quotient q and remainder r such that
// q = f(x/y)
// r = x - y*q
// where f is described by the rounding mode,
// which must be one of `TRUNC`, `FLOOR`, `ROUND` or `CEIL`.
// Divide sets z to q if z != nil, updates r if r != nil,
// and returns the pair (z, r) if y != 0.
// If y == 0, a division-by-zero run-time panic occurs.
export function (mutable z: &Int).divide(x: &Int, y: &Int, mutable r: &Int, mode: RoundingMode) -> (&Int, &Int) {
    let mutable z_abs: Nat = nil
    if z != nil {
        z_abs = z.abs_field
    }
    let mutable r_neg: boolean = false
    let mutable r_abs: Nat = nil
    if r != nil {
        r_abs = r.abs_field
    }
    let mutable y_abs = y.abs_field
    if z == y or alias(z_abs, y.abs_field) {
        y_abs = (nil as Nat).set(y.abs_field)
    }
    let neg = x.neg_field != y.neg_field
    (z_abs, r_abs) = z_abs.div(nil, r_abs, x.abs_field, y.abs_field)
    if r_abs.length() > 0 {
        when mode is {
            TRUNC => {
                r_neg = x.neg_field
            }
            FLOOR => {
                r_neg = y.neg_field
                if neg {
                    z_abs = z_abs.add(z_abs, nat_one)
                    r_abs = r_abs.sub(y_abs, r_abs)
                }
            }
            CEIL => {
                r_neg = not y.neg_field
                if not neg {
                    z_abs = z_abs.add(z_abs, nat_one)
                    r_abs = r_abs.sub(y_abs, r_abs)
                }
            }
            ROUND => {
                when (nil as Nat).mul(nil, r_abs, nat_two).cmp(y_abs) is {
                    -1 => {
                        r_neg = x.neg_field
                    }
                    0 => {
                        let even = z_abs.length() == 0 or z_abs[0] & 1 == 0
                        if even {
                            r_neg = x.neg_field
                            break
                        }
                        {
                            r_neg = not x.neg_field
                            z_abs = z_abs.add(z_abs, nat_one)
                            r_abs = r_abs.sub(y_abs, r_abs)
                        }
                    }
                    1 => {
                        r_neg = not x.neg_field
                        z_abs = z_abs.add(z_abs, nat_one)
                        r_abs = r_abs.sub(y_abs, r_abs)
                    }
                }
            }
            _ => {
                panic("unsupported rounding mode")
            }
        }
    }
    if z != nil {
        z.abs_field = z_abs
        z.neg_field = neg and z_abs.length() > 0
    }
    if r != nil {
        r.abs_field = r_abs
        r.neg_field = r_neg
    }
    return (z, r)
}

// Int.cmp compares x and y and returns:
// - -1 if x < y;
// - 0 if x == y;
// - +1 if x > y.
export function (x: &Int).cmp(y: &Int) -> integer {
    let mutable r: integer = 0
    when {
        x == y => {
        }
        x.neg_field == y.neg_field => {
            r = x.abs_field.cmp(y.abs_field)
            if x.neg_field {
                r = -r
            }
        }
        x.neg_field => {
            r = -1
        }
        _ => {
            r = 1
        }
    }
    return r
}

// Int.cmp_abs compares the absolute values of x and y and returns:
// - -1 if |x| < |y|;
// - 0 if |x| == |y|;
// - +1 if |x| > |y|.
export function (x: &Int).cmp_abs(y: &Int) -> integer {
    return x.abs_field.cmp(y.abs_field)
}

// low32 returns the least significant 32 bits of x.
function low32(x: Nat) -> uint32 {
    if x.length() == 0 {
        return 0
    }
    return x[0] as uint32
}

// low64 returns the least significant 64 bits of x.
function low64(x: Nat) -> uint64 {
    if x.length() == 0 {
        return 0
    }
    let v = x[0] as uint64
    if W == 32 and x.length() > 1 {
        return ((x[1] as uint64) << 32) | v
    }
    return v
}

// Int.int64 returns the int64 representation of x.
// If x cannot be represented in an int64, the result is undefined.
export function (x: &Int).int64() -> int64 {
    let mutable v = low64(x.abs_field) as int64
    if x.neg_field {
        v = -v
    }
    return v
}

// Int.uint64 returns the uint64 representation of x.
// If x cannot be represented in a uint64, the result is undefined.
export function (x: &Int).uint64() -> uint64 {
    return low64(x.abs_field)
}

// Int.is_int64 reports whether x can be represented as an int64.
export function (x: &Int).is_int64() -> boolean {
    if x.abs_field.length() <= 64 / W {
        let w = low64(x.abs_field) as int64
        return w >= 0 or (x.neg_field and w == -w)
    }
    return false
}

// Int.is_uint64 reports whether x can be represented as a uint64.
export function (x: &Int).is_uint64() -> boolean {
    return not x.neg_field and x.abs_field.length() <= 64 / W
}

// Int.float64 returns the float64 value nearest x,
// and an indication of any rounding that occurred.
export function (x: &Int).float64() -> (float, Accuracy) {
    let n = x.abs_field.bit_len()
    if n == 0 {
        return (0.0, EXACT)
    }
    if n <= 53 or (n < 64 and n - (x.abs_field.trailing_zero_bits() as integer) <= 53) {
        let mutable f = low64(x.abs_field) as float
        if x.neg_field {
            f = -f
        }
        return (f, EXACT)
    }
    return (&FloatValue {}).set_int(x).float64()
}

// Int.set_string sets z to the value of s, interpreted in the given base,
// and returns z and a boolean indicating success. The entire string
// (not just a prefix) must be valid for success. If SetString fails,
// the value of z is undefined but the returned value is nil.
// The base argument must be 0 or a value between 2 and `MAX_BASE`.
// For base 0, the number prefix determines the actual base: A prefix of
// “0b” or “0B” selects base 2, “0”, “0o” or “0O” selects base 8,
// and “0x” or “0X” selects base 16. Otherwise, the selected base is 10
// and no prefix is accepted.
// For bases <= 36, lower and upper case letters are considered the same:
// The letters 'a' to 'z' and 'A' to 'Z' represent digit values 10 to 35.
// For bases > 36, the upper case letters 'A' to 'Z' represent the digit
// values 36 to 61.
// For base 0, an underscore character “_” may appear between a base
// prefix and an adjacent digit, and between successive digits; such
// underscores do not change the value of the number.
// Incorrect placement of underscores is reported as an error if there
// are no other errors. If base != 0, underscores are not recognized
// and act like any other character that is not a valid digit.
export function (mutable z: &Int).set_string(s: string, base: integer) -> (&Int, boolean) {
    return z.set_from_scanner(strings::new_reader(s), base)
}

// Int.set_from_scanner implements SetString given an io.ByteScanner.
// For documentation see comments of SetString.
function (mutable z: &Int).set_from_scanner(r: io::ByteScanner, base: integer) -> (&Int, boolean) {
    {
        let (_, _, err) = z.scan_inner(r, base)
        if err != nil {
            return (nil, false)
        }
    }
    {
        let (_, err) = r.read_byte()
        if err != io::eof {
            return (nil, false)
        }
    }
    return (z, true)
}

// Int.set_bytes interprets buf as the bytes of a big-endian unsigned
// integer, sets z to that value, and returns z.
export function (mutable z: &Int).set_bytes(buf: [byte]) -> &Int {
    z.abs_field = z.abs_field.set_bytes(buf)
    z.neg_field = false
    return z
}

// Int.bytes returns the absolute value of x as a big-endian byte slice.
// To use a fixed length slice, or a preallocated one, use `Int.fill_bytes`.
export function (x: &Int).bytes() -> [byte] {
    let buf = ([byte])::with_length(x.abs_field.length() * S)
    return buf[x.abs_field.bytes(buf)..]
}

// Int.fill_bytes sets buf to the absolute value of x, storing it as a zero-extended
// big-endian byte slice, and returns buf.
// If the absolute value of x doesn't fit in buf, FillBytes will panic.
export function (x: &Int).fill_bytes(buf: [byte]) -> [byte] {
    buf.clear()
    x.abs_field.bytes(buf)
    return buf
}

// Int.bit_len returns the length of the absolute value of x in bits.
// The bit length of 0 is 0.
export function (x: &Int).bit_len() -> integer {
    return x.abs_field.bit_len()
}

// Int.trailing_zero_bits returns the number of consecutive least significant zero
// bits of |x|.
export function (x: &Int).trailing_zero_bits() -> uint {
    return x.abs_field.trailing_zero_bits()
}

// Int.exp sets z = x**y mod |m| (i.e. the sign of m is ignored), and returns z.
// If m == nil or m == 0, z = x**y unless y <= 0 then z = 1. If m != 0, y < 0,
// and x and m are not relatively prime, z is unchanged and nil is returned.
// Modular exponentiation of inputs of a particular size is not a
// cryptographically constant-time operation.
export function (mutable z: &Int).exp(x: &Int, y: &Int, m: &Int) -> &Int {
    return z.exp_inner(x, y, m, false)
}

function (mutable z: &Int).exp_slow(x: &Int, y: &Int, m: &Int) -> &Int {
    return z.exp_inner(x, y, m, true)
}

function (mutable z: &Int).exp_inner(x: &Int, y: &Int, mutable m: &Int, slow: boolean) -> &Int {
    let mutable x_words = x.abs_field
    if y.neg_field {
        if m == nil or m.abs_field.length() == 0 {
            return z.set_int64(1)
        }
        let inverse = (&Int {}).mod_inverse(x, m)
        if inverse == nil {
            return nil
        }
        x_words = inverse.abs_field
    }
    let y_words = y.abs_field
    let mutable m_words: Nat = nil
    if m != nil {
        if z == m or alias(z.abs_field, m.abs_field) {
            m = (&Int {}).set(m)
        }
        m_words = m.abs_field
    }
    z.abs_field = z.abs_field.exp_nn(nil, x_words, y_words, m_words, slow)
    z.neg_field = z.abs_field.length() > 0 and x.neg_field and y_words.length() > 0 and y_words[0] & 1 == 1
    if z.neg_field and m_words.length() > 0 {
        z.abs_field = z.abs_field.sub(m_words, z.abs_field)
        z.neg_field = false
    }
    return z
}

// Int.gcd sets z to the greatest common divisor of a and b and returns z.
// If x or y are not nil, GCD sets their value such that z = a*x + b*y.
// a and b may be positive, zero or negative. (Before Go 1.14 both had
// to be > 0.) Regardless of the signs of a and b, z is always >= 0.
// If a == b == 0, GCD sets z = x = y = 0.
// If a == 0 and b != 0, GCD sets z = |b|, x = 0, y = sign(b) * 1.
// If a != 0 and b == 0, GCD sets z = |a|, x = sign(a) * 1, y = 0.
export function (mutable z: &Int).gcd(mutable x: &Int, mutable y: &Int, a: &Int, b: &Int) -> &Int {
    if a.abs_field.length() == 0 or b.abs_field.length() == 0 {
        let len_a = a.abs_field.length()
        let len_b = b.abs_field.length()
        let neg_a = a.neg_field
        let neg_b = b.neg_field
        if len_a == 0 {
            z.set(b)
        } else {
            z.set(a)
        }
        z.neg_field = false
        if x != nil {
            if len_a == 0 {
                x.set_uint64(0)
            } else {
                x.set_uint64(1)
                x.neg_field = neg_a
            }
        }
        if y != nil {
            if len_b == 0 {
                y.set_uint64(0)
            } else {
                y.set_uint64(1)
                y.neg_field = neg_b
            }
        }
        return z
    }
    return z.lehmer_gcd(x, y, a, b)
}

//go:linkname lehmer_simulate math/big.lehmerSimulate
// lehmer_simulate attempts to simulate several Euclidean update steps
// using the leading digits of A and B.  It returns u0, u1, v0, v1
// such that A and B can be updated as:
// A = u0*A + v0*B
// B = u1*A + v1*B
// Requirements: A >= B and B.abs.length() >= 2
// Since we are calculating with full words to avoid overflow,
// we use 'even' to track the sign of the cosequences.
// For even iterations: u0, v1 >= 0 && u1, v0 <= 0
// For odd  iterations: u0, v1 <= 0 && u1, v0 >= 0
function lehmer_simulate(a: &Int, b: &Int) -> (Word, Word, Word, Word, boolean) {
    let mutable u0: Word = 0
    let mutable u1: Word = 0
    let mutable v0: Word = 0
    let mutable v1: Word = 0
    let mutable even: boolean = false
    let mutable a1: Word = 0
    let mutable a2: Word = 0
    let mutable u2: Word = 0
    let mutable v2: Word = 0
    let m = b.abs_field.length()
    let n = a.abs_field.length()
    let h = nlz(a.abs_field[n - 1])
    a1 = (a.abs_field[n - 1] << h) | (a.abs_field[n - 2] >> (W - h))
    when {
        n == m => {
            a2 = (b.abs_field[n - 1] << h) | (b.abs_field[n - 2] >> (W - h))
        }
        n == m + 1 => {
            a2 = b.abs_field[n - 2] >> (W - h)
        }
        _ => {
            a2 = 0
        }
    }
    even = false
    (u0, u1, u2) = (0, 1, 0)
    (v0, v1, v2) = (0, 0, 1)
    while a2 >= v2 and a1 - a2 >= v1 + v2 {
        let q = a1 / a2
        let r = a1 % a2
        (a1, a2) = (a2, r)
        (u0, u1, u2) = (u1, u2, u1 + q * u2)
        (v0, v1, v2) = (v1, v2, v1 + q * v2)
        even = not even
    }
    return (u0, u1, v0, v1, even)
}

//go:linkname lehmer_update math/big.lehmerUpdate
// lehmer_update updates the inputs A and B such that:
// A = u0*A + v0*B
// B = u1*A + v1*B
// where the signs of u0, u1, v0, v1 are given by even
// For even == true: u0, v1 >= 0 && u1, v0 <= 0
// For even == false: u0, v1 <= 0 && u1, v0 >= 0
// q, r, s, t are temporary variables to avoid allocations in the multiplication.
function lehmer_update(mutable a: &Int, mutable b: &Int, q: &Int, r: &Int, u0: Word, u1: Word, v0: Word, v1: Word, even: boolean) {
    mul_w(q, b, even, v0)
    mul_w(r, a, even, u1)
    mul_w(a, a, not even, u0)
    mul_w(b, b, not even, v1)
    a.add(a, q)
    b.add(b, r)
}

//go:linkname mul_w math/big.mulW
// mul_w sets z = x * (-?)w
// where the minus sign is present when neg is true.
function mul_w(mutable z: &Int, x: &Int, neg: boolean, w: Word) {
    z.abs_field = z.abs_field.mul_add_ww(x.abs_field, w, 0)
    z.neg_field = x.neg_field != neg
}

//go:linkname euclid_update math/big.euclidUpdate
// euclid_update performs a single step of the Euclidean GCD algorithm
// if extended is true, it also updates the cosequence Ua, Ub.
// q and r are used as temporaries; the initial values are ignored.
function euclid_update(a: &Int, b: &Int, mutable ua: &Int, mutable ub: &Int, mutable q: &Int, r: &Int, extended: boolean) -> (&Int, &Int, &Int, &Int, &Int) {
    q.quo_rem(a, b, r)
    if extended {
        q.mul(q, ub)
        (ua, ub) = (ub, ua)
        ub.sub(ub, q)
    }
    return (b, r, a, ua, ub)
}

// Int.lehmer_gcd sets z to the greatest common divisor of a and b,
// which both must be != 0, and returns z.
// If x or y are not nil, their values are set such that z = a*x + b*y.
// See Knuth, The Art of Computer Programming, Vol. 2, Section 4.5.2, Algorithm L.
// This implementation uses the improved condition by Collins requiring only one
// quotient and avoiding the possibility of single Word overflow.
// See Jebelean, "Improving the multiprecision Euclidean algorithm",
// Design and Implementation of Symbolic Computation Systems, pp 45-58.
// The cosequences are updated according to Algorithm 10.45 from
// Cohen et al. "Handbook of Elliptic and Hyperelliptic Curve Cryptography" pp 192.
function (mutable z: &Int).lehmer_gcd(mutable x: &Int, mutable y: &Int, a: &Int, b: &Int) -> &Int {
    let mutable a_1: &Int = nil
    let mutable b_1: &Int = nil
    let mutable ua_1: &Int = nil
    let mutable ub_1: &Int = nil
    a_1 = (&Int {}).abs(a)
    b_1 = (&Int {}).abs(b)
    let extended = x != nil or y != nil
    if extended {
        ua_1 = (&Int {}).set_int64(1)
        ub_1 = &Int {}
    }
    let q = &Int {}
    let mutable r = &Int {}
    if a_1.abs_field.cmp(b_1.abs_field) < 0 {
        (a_1, b_1) = (b_1, a_1)
        (ub_1, ua_1) = (ua_1, ub_1)
    }
    while b_1.abs_field.length() > 1 {
        let (u0, u1, v0, v1, even) = lehmer_simulate(a_1, b_1)
        if v0 != 0 {
            lehmer_update(a_1, b_1, q, r, u0, u1, v0, v1, even)
            if extended {
                lehmer_update(ua_1, ub_1, q, r, u0, u1, v0, v1, even)
            }
        } else {
            (a_1, b_1, r, ua_1, ub_1) = euclid_update(a_1, b_1, ua_1, ub_1, q, r, extended)
        }
    }
    if b_1.abs_field.length() > 0 {
        if a_1.abs_field.length() > 1 {
            (a_1, b_1, r, ua_1, ub_1) = euclid_update(a_1, b_1, ua_1, ub_1, q, r, extended)
        }
        if b_1.abs_field.length() > 0 {
            let mutable a_word = a_1.abs_field[0]
            let mutable b_word = b_1.abs_field[0]
            if extended {
                let mutable ua: Word = 0
                let mutable ub: Word = 0
                let mutable va: Word = 0
                let mutable vb: Word = 0
                (ua, ub) = (1, 0)
                (va, vb) = (0, 1)
                let mutable even = true
                while b_word != 0 {
                    let q = a_word / b_word
                    let r = a_word % b_word
                    (a_word, b_word) = (b_word, r)
                    (ua, ub) = (ub, ua + q * ub)
                    (va, vb) = (vb, va + q * vb)
                    even = not even
                }
                mul_w(ua_1, ua_1, not even, ua)
                mul_w(ub_1, ub_1, even, va)
                ua_1.add(ua_1, ub_1)
            } else {
                while b_word != 0 {
                    (a_word, b_word) = (b_word, a_word % b_word)
                }
            }
            a_1.abs_field[0] = a_word
        }
    }
    let neg_a = a.neg_field
    if y != nil {
        if y == b {
            b_1.set(b)
        } else {
            b_1 = b
        }
        y.mul(a, ua_1)
        if neg_a {
            y.neg_field = not y.neg_field
        }
        y.sub(a_1, y)
        y.div(y, b_1)
    }
    if x != nil {
        x.set(ua_1)
        if neg_a {
            x.neg_field = not x.neg_field
        }
    }
    z.set(a_1)
    return z
}

// Int.rand sets z to a pseudo-random number in [0, n) and returns z.
// As this uses the [math/rand] package, it must not be used for
// security-sensitive work. Use [crypto/rand.Int] instead.
export function (mutable z: &Int).rand(rnd: &rand::Rand, n: &Int) -> &Int {
    if n.neg_field or n.abs_field.length() == 0 {
        z.neg_field = false
        z.abs_field = nil
        return z
    }
    z.neg_field = false
    z.abs_field = z.abs_field.random(rnd, n.abs_field, n.abs_field.bit_len())
    return z
}

// Int.mod_inverse sets z to the multiplicative inverse of g in the ring ℤ/nℤ
// and returns z. If g and n are not relatively prime, g has no multiplicative
// inverse in the ring ℤ/nℤ.  In this case, z is unchanged and the return value
// is nil. If n == 0, a division-by-zero run-time panic occurs.
export function (mutable z: &Int).mod_inverse(mutable g: &Int, mutable n: &Int) -> &Int {
    if n.neg_field {
        let mutable n2 = Int {}
        n = n2.neg(n)
    }
    if g.neg_field {
        let mutable g2 = Int {}
        g = g2.mod(g, n)
    }
    let mutable d = Int {}
    let mutable x = Int {}
    d.gcd(&x, nil, g, n)
    if d.cmp(int_one) != 0 {
        return nil
    }
    if x.neg_field {
        z.add(&x, n)
    } else {
        z.set(&x)
    }
    return z
}

function (z: Nat).mod_inverse(g: Nat, n: Nat) -> Nat {
    return (&Int { abs_field: z }).mod_inverse(&Int { abs_field: g }, &Int { abs_field: n }).abs_field
}

//go:linkname jacobi math/big.Jacobi
// jacobi returns the Jacobi symbol (x/y), either +1, -1, or 0.
// The y argument must be an odd integer.
export function jacobi(x: &Int, mutable y: &Int) -> integer {
    if y.abs_field.length() == 0 or y.abs_field[0] & 1 == 0 {
        panic(fmt::sprintf("big: invalid 2nd argument to Int.Jacobi: need odd integer but got %s", y.string()))
    }
    let mutable a = Int {}
    let mutable b = Int {}
    let mutable c = Int {}
    a.set(x)
    b.set(y)
    let mutable j = 1
    if b.neg_field {
        if a.neg_field {
            j = -1
        }
        b.neg_field = false
    }
    loop {
        if b.cmp(int_one) == 0 {
            return j
        }
        if a.abs_field.length() == 0 {
            return 0
        }
        a.mod(&a, &b)
        if a.abs_field.length() == 0 {
            return 0
        }
        let s = a.abs_field.trailing_zero_bits()
        if s & 1 != 0 {
            let bmod8 = b.abs_field[0] & 7
            if bmod8 == 3 or bmod8 == 5 {
                j = -j
            }
        }
        c.rsh(&a, s)
        if b.abs_field[0] & 3 == 3 and c.abs_field[0] & 3 == 3 {
            j = -j
        }
        a.set(&b)
        b.set(&c)
    }
}

// modSqrt3Mod4 uses the identity
// (a^((p+1)/4))^2  mod p
// == u^(p+1)          mod p
// == u^2              mod p
// to calculate the square root of any quadratic residue mod p quickly for 3
// mod 4 primes.
function (mutable z: &Int).mod_sqrt3_mod4_prime(x: &Int, p: &Int) -> &Int {
    let mutable e = (&Int {}).add(p, int_one)
    e.rsh(e, 2)
    z.exp(x, e, p)
    return z
}

// Int.mod_sqrt5_mod8_prime uses Atkin's observation that 2 is not a square mod p
// alpha ==  (2*a)^((p-5)/8)    mod p
// beta  ==  2*a*alpha^2        mod p  is a square root of -1
// b     ==  a*alpha*(beta-1)   mod p  is a square root of a
// to calculate the square root of any quadratic residue mod p quickly for 5
// mod 8 primes.
function (mutable z: &Int).mod_sqrt5_mod8_prime(x: &Int, p: &Int) -> &Int {
    let e = (&Int {}).rsh(p, 3)
    let tx = (&Int {}).lsh(x, 1)
    let alpha = (&Int {}).exp(tx, e, p)
    let mutable beta = (&Int {}).mul(alpha, alpha)
    beta.mod(beta, p)
    beta.mul(beta, tx)
    beta.mod(beta, p)
    beta.sub(beta, int_one)
    beta.mul(beta, x)
    beta.mod(beta, p)
    beta.mul(beta, alpha)
    z.mod(beta, p)
    return z
}

// Int.mod_sqrt_tonelli_shanks uses the Tonelli-Shanks algorithm to find the square
// root of a quadratic residue modulo any prime.
function (mutable z: &Int).mod_sqrt_tonelli_shanks(x: &Int, p: &Int) -> &Int {
    let mutable s = Int {}
    s.sub(p, int_one)
    let e = s.abs_field.trailing_zero_bits()
    s.rsh(&s, e)
    let mutable n = Int {}
    n.set_int64(2)
    while jacobi(&n, p) != -1 {
        n.add(&n, int_one)
    }
    let mutable y = Int {}
    let mutable b = Int {}
    let mutable g = Int {}
    let mutable t = Int {}
    y.add(&s, int_one)
    y.rsh(&y, 1)
    y.exp(x, &y, p)
    b.exp(x, &s, p)
    g.exp(&n, &s, p)
    let mutable r = e
    loop {
        let mutable m: uint = 0
        t.set(&b)
        while t.cmp(int_one) != 0 {
            t.mul(&t, &t).mod(&t, p)
            m += 1
        }
        if m == 0 {
            return z.set(&y)
        }
        t.set_int64(0).set_bit(&t, (r - m - 1) as integer, 1).exp(&g, &t, p)
        g.mul(&t, &t).mod(&g, p)
        y.mul(&y, &t).mod(&y, p)
        b.mul(&b, &g).mod(&b, p)
        r = m
    }
}

// Int.mod_sqrt sets z to a square root of x mod p if such a square root exists, and
// returns z. The modulus p must be an odd prime. If x is not a square mod p,
// ModSqrt leaves z unchanged and returns nil. This function panics if p is
// not an odd integer, its behavior is undefined if p is odd but not prime.
export function (mutable z: &Int).mod_sqrt(mutable x: &Int, p: &Int) -> &Int {
    when jacobi(x, p) is {
        -1 => {
            return nil
        }
        0 => {
            return z.set_int64(0)
        }
        1 => {
            break
        }
    }
    if x.neg_field or x.cmp(p) >= 0 {
        x = (&Int {}).mod(x, p)
    }
    when {
        p.abs_field[0] % 4 == 3 => {
            return z.mod_sqrt3_mod4_prime(x, p)
        }
        p.abs_field[0] % 8 == 5 => {
            return z.mod_sqrt5_mod8_prime(x, p)
        }
        _ => {
            return z.mod_sqrt_tonelli_shanks(x, p)
        }
    }
}

// Int.lsh sets z = x << n and returns z.
export function (mutable z: &Int).lsh(x: &Int, n: uint) -> &Int {
    z.abs_field = z.abs_field.lsh(x.abs_field, n)
    z.neg_field = x.neg_field
    return z
}

// Int.rsh sets z = x >> n and returns z.
export function (mutable z: &Int).rsh(x: &Int, n: uint) -> &Int {
    if x.neg_field {
        let mutable t = z.abs_field.sub(x.abs_field, nat_one)
        t = t.rsh(t, n)
        z.abs_field = t.add(t, nat_one)
        z.neg_field = true
        return z
    }
    z.abs_field = z.abs_field.rsh(x.abs_field, n)
    z.neg_field = false
    return z
}

// Int.bit returns the value of the i'th bit of x. That is, it
// returns (x>>i)&1. The bit index i must be >= 0.
export function (x: &Int).bit(i: integer) -> uint {
    if i == 0 {
        if x.abs_field.length() > 0 {
            return (x.abs_field[0] & 1) as uint
        }
        return 0
    }
    if i < 0 {
        panic("negative bit index")
    }
    if x.neg_field {
        let t = (nil as Nat).sub(x.abs_field, nat_one)
        return t.bit(i as uint) ^ 1
    }
    return x.abs_field.bit(i as uint)
}

// Int.set_bit sets z to x, with x's i'th bit set to b (0 or 1).
// That is,
// - if b is 1, SetBit sets z = x | (1 << i);
// - if b is 0, SetBit sets z = x &^ (1 << i);
// - if b is not 0 or 1, SetBit will panic.
export function (mutable z: &Int).set_bit(x: &Int, i: integer, b: uint) -> &Int {
    if i < 0 {
        panic("negative bit index")
    }
    if x.neg_field {
        let mutable t = z.abs_field.sub(x.abs_field, nat_one)
        t = t.set_bit(t, i as uint, b ^ 1)
        z.abs_field = t.add(t, nat_one)
        z.neg_field = z.abs_field.length() > 0
        return z
    }
    z.abs_field = z.abs_field.set_bit(x.abs_field, i as uint, b)
    z.neg_field = false
    return z
}

// Int.and sets z = x & y and returns z.
export function (mutable z: &Int).and(mutable x: &Int, mutable y: &Int) -> &Int {
    if x.neg_field == y.neg_field {
        if x.neg_field {
            let x1 = (nil as Nat).sub(x.abs_field, nat_one)
            let y1 = (nil as Nat).sub(y.abs_field, nat_one)
            z.abs_field = z.abs_field.add(z.abs_field.or(x1, y1), nat_one)
            z.neg_field = true
            return z
        }
        z.abs_field = z.abs_field.and(x.abs_field, y.abs_field)
        z.neg_field = false
        return z
    }
    if x.neg_field {
        (x, y) = (y, x)
    }
    let y1 = (nil as Nat).sub(y.abs_field, nat_one)
    z.abs_field = z.abs_field.and_not(x.abs_field, y1)
    z.neg_field = false
    return z
}

// Int.and_not sets z = x &^ y and returns z.
export function (mutable z: &Int).and_not(x: &Int, y: &Int) -> &Int {
    if x.neg_field == y.neg_field {
        if x.neg_field {
            let x1 = (nil as Nat).sub(x.abs_field, nat_one)
            let y1 = (nil as Nat).sub(y.abs_field, nat_one)
            z.abs_field = z.abs_field.and_not(y1, x1)
            z.neg_field = false
            return z
        }
        z.abs_field = z.abs_field.and_not(x.abs_field, y.abs_field)
        z.neg_field = false
        return z
    }
    if x.neg_field {
        let x1 = (nil as Nat).sub(x.abs_field, nat_one)
        z.abs_field = z.abs_field.add(z.abs_field.or(x1, y.abs_field), nat_one)
        z.neg_field = true
        return z
    }
    let y1 = (nil as Nat).sub(y.abs_field, nat_one)
    z.abs_field = z.abs_field.and(x.abs_field, y1)
    z.neg_field = false
    return z
}

// Int.or sets z = x | y and returns z.
export function (mutable z: &Int).or(mutable x: &Int, mutable y: &Int) -> &Int {
    if x.neg_field == y.neg_field {
        if x.neg_field {
            let x1 = (nil as Nat).sub(x.abs_field, nat_one)
            let y1 = (nil as Nat).sub(y.abs_field, nat_one)
            z.abs_field = z.abs_field.add(z.abs_field.and(x1, y1), nat_one)
            z.neg_field = true
            return z
        }
        z.abs_field = z.abs_field.or(x.abs_field, y.abs_field)
        z.neg_field = false
        return z
    }
    if x.neg_field {
        (x, y) = (y, x)
    }
    let y1 = (nil as Nat).sub(y.abs_field, nat_one)
    z.abs_field = z.abs_field.add(z.abs_field.and_not(y1, x.abs_field), nat_one)
    z.neg_field = true
    return z
}

// Int.xor sets z = x ^ y and returns z.
export function (mutable z: &Int).xor(mutable x: &Int, mutable y: &Int) -> &Int {
    if x.neg_field == y.neg_field {
        if x.neg_field {
            let x1 = (nil as Nat).sub(x.abs_field, nat_one)
            let y1 = (nil as Nat).sub(y.abs_field, nat_one)
            z.abs_field = z.abs_field.xor(x1, y1)
            z.neg_field = false
            return z
        }
        z.abs_field = z.abs_field.xor(x.abs_field, y.abs_field)
        z.neg_field = false
        return z
    }
    if x.neg_field {
        (x, y) = (y, x)
    }
    let y1 = (nil as Nat).sub(y.abs_field, nat_one)
    z.abs_field = z.abs_field.add(z.abs_field.xor(x.abs_field, y1), nat_one)
    z.neg_field = true
    return z
}

// Int.not sets z = ^x and returns z.
export function (mutable z: &Int).not(x: &Int) -> &Int {
    if x.neg_field {
        z.abs_field = z.abs_field.sub(x.abs_field, nat_one)
        z.neg_field = false
        return z
    }
    z.abs_field = z.abs_field.add(x.abs_field, nat_one)
    z.neg_field = true
    return z
}

// Int.sqrt sets z to ⌊√x⌋, the largest integer such that z² ≤ x, and returns z.
// It panics if x is negative.
export function (mutable z: &Int).sqrt(x: &Int) -> &Int {
    if x.neg_field {
        panic("square root of negative number")
    }
    z.neg_field = false
    z.abs_field = z.abs_field.sqrt(nil, x.abs_field)
    return z
}

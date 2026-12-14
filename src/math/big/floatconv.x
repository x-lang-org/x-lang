// Copyright 2015 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.
// This file implements string-to-Float conversion functions.

// Translated from go1.27.5 src/math/big/floatconv.go
module big

import fmt
import io
import strings
import unsafe as _

//go:linkname float_zero math/big.floatZero
let mutable float_zero: FloatValue

// FloatValue.set_string sets z to the value of s and returns z and a boolean indicating
// success. s must be a floating-point number of the same format as accepted
// by `FloatValue.parse`, with base argument 0. The entire string (not just a prefix) must
// be valid for success. If the operation failed, the value of z is undefined
// but the returned value is nil.
export function (mutable z: &FloatValue).set_string(s: string) -> (&FloatValue, boolean) {
    {
        let (f, _, err) = z.parse(s, 0)
        if err == nil {
            return (f, true)
        }
    }
    return (nil, false)
}

// FloatValue.scan_inner is like Parse but reads the longest possible prefix representing a valid
// floating point number from an io.ByteScanner rather than a string. It serves
// as the implementation of Parse. It does not recognize ±Inf and does not expect
// EOF at the end.
function (mutable z: &FloatValue).scan_inner(r: io::ByteScanner, base: integer) -> (&FloatValue, integer, Error) {
    let mutable f: &FloatValue = nil
    let mutable b: integer = 0
    let mutable err: Error = nil
    let mutable prec = z.prec_field
    if prec == 0 {
        prec = 64
    }
    z.form = ZERO
    (z.neg_field, err) = scan_sign(r)
    if err != nil {
        return (f, b, err)
    }
    let mutable fcount: integer = 0
    (z.mant, b, fcount, err) = z.mant.scan(r, base, true)
    if err != nil {
        return (f, b, err)
    }
    let mutable exp: int64 = 0
    let mutable ebase: integer = 0
    (exp, ebase, err) = scan_exponent(r, true, base == 0)
    if err != nil {
        return (f, b, err)
    }
    if z.mant.length() == 0 {
        z.prec_field = prec
        z.acc_field = EXACT
        z.form = ZERO
        f = z
        return (f, b, err)
    }
    let mutable exp2 = (z.mant.length() as int64) * W - fnorm(z.mant)
    let mutable exp5 = 0 as int64
    if fcount < 0 {
        let d = fcount as int64
        when b is {
            10 => {
                exp5 = d
                {
                    exp2 += d
                }
            }
            2 => {
                exp2 += d
            }
            8 => {
                exp2 += d * 3
            }
            16 => {
                exp2 += d * 4
            }
            _ => {
                panic("unexpected mantissa base")
            }
        }
    }
    when ebase is {
        10 => {
            exp5 += exp
            {
                exp2 += exp
            }
        }
        2 => {
            exp2 += exp
        }
        _ => {
            panic("unexpected exponent base")
        }
    }
    if MIN_EXP <= exp2 and exp2 <= MAX_EXP {
        z.prec_field = prec
        z.form = FINITE
        z.exp = exp2 as int32
        f = z
    } else {
        err = fmt::errorf("exponent overflow")
        return (f, b, err)
    }
    if exp5 == 0 {
        z.round(0)
        return (f, b, err)
    }
    let mutable p = (&FloatValue {}).set_prec(z.prec() + 64)
    if exp5 < 0 {
        z.quo(z, p.pow5((-exp5) as uint64))
    } else {
        z.mul(z, p.pow5(exp5 as uint64))
    }
    return (f, b, err)
}

// These powers of 5 fit into a uint64.
// for p, q := uint64(0), uint64(1); p < q; p, q = q, q*5 {
// fmt.Println(q)
// }
let pow5tab = ([uint64; 28]) { 1, 5, 25, 125, 625, 3125, 15625, 78125, 390625, 1953125, 9765625, 48828125, 244140625, 1220703125, 6103515625, 30517578125, 152587890625, 762939453125, 3814697265625, 19073486328125, 95367431640625, 476837158203125, 2384185791015625, 11920928955078125, 59604644775390625, 298023223876953125, 1490116119384765625, 7450580596923828125 }

// FloatValue.pow5 sets z to 5**n and returns z.
// n must not be negative.
function (mutable z: &FloatValue).pow5(mutable n: uint64) -> &FloatValue {
    const M = (pow5tab.length() - 1) as uint64
    if n <= M {
        return z.set_uint64(pow5tab[n])
    }
    z.set_uint64(pow5tab[M])
    n -= M
    let mutable f = (&FloatValue {}).set_prec(z.prec() + 64).set_uint64(5)
    while n > 0 {
        if n & 1 != 0 {
            z.mul(z, f)
        }
        f.mul(f, f)
        n >>= 1
    }
    return z
}

// FloatValue.parse parses s which must contain a text representation of a floating-
// point number with a mantissa in the given conversion base (the exponent
// is always a decimal number), or a string representing an infinite value.
// For base 0, an underscore character “_” may appear between a base
// prefix and an adjacent digit, and between successive digits; such
// underscores do not change the value of the number, or the returned
// digit count. Incorrect placement of underscores is reported as an
// error if there are no other errors. If base != 0, underscores are
// not recognized and thus terminate scanning like any other character
// that is not a valid radix point or digit.
// It sets z to the (possibly rounded) value of the corresponding floating-
// point value, and returns z, the actual base b, and an error err, if any.
// The entire string (not just a prefix) must be consumed for success.
// If z's precision is 0, it is changed to 64 before rounding takes effect.
// The number must be of the form:
// number    = [ sign ] ( float | "inf" | "Inf" ) .
// sign      = "+" | "-" .
// float     = ( mantissa | prefix pmantissa ) [ exponent ] .
// prefix    = "0" [ "b" | "B" | "o" | "O" | "x" | "X" ] .
// mantissa  = digits "." [ digits ] | digits | "." digits .
// pmantissa = [ "_" ] digits "." [ digits ] | [ "_" ] digits | "." digits .
// exponent  = ( "e" | "E" | "p" | "P" ) [ sign ] digits .
// digits    = digit { [ "_" ] digit } .
// digit     = "0" ... "9" | "a" ... "z" | "A" ... "Z" .
// The base argument must be 0, 2, 8, 10, or 16. Providing an invalid base
// argument will lead to a run-time panic.
// For base 0, the number prefix determines the actual base: A prefix of
// “0b” or “0B” selects base 2, “0o” or “0O” selects base 8, and
// “0x” or “0X” selects base 16. Otherwise, the actual base is 10 and
// no prefix is accepted. The octal prefix "0" is not supported (a leading
// "0" is simply considered a "0").
// A "p" or "P" exponent indicates a base 2 (rather than base 10) exponent;
// for instance, "0x1.fffffffffffffp1023" (using base 0) represents the
// maximum float64 value. For hexadecimal mantissae, the exponent character
// must be one of 'p' or 'P', if present (an "e" or "E" exponent indicator
// cannot be distinguished from a mantissa digit).
// The returned *Float f is nil and the value of z is valid but not
// defined if an error is reported.
export function (mutable z: &FloatValue).parse(s: string, base: integer) -> (&FloatValue, integer, Error) {
    let mutable f: &FloatValue = nil
    let mutable b: integer = 0
    let mutable err: Error = nil
    if s.length() == 3 and (s == "Inf" or s == "inf") {
        f = z.set_inf(false)
        return (f, b, err)
    }
    if s.length() == 4 and (s[0] == '+' or s[0] == '-') and (s[1..] == "Inf" or s[1..] == "inf") {
        f = z.set_inf(s[0] == '-')
        return (f, b, err)
    }
    let mutable r = strings::new_reader(s)
    {
        (f, b, err) = z.scan_inner(r, base)
        if err != nil {
            return (f, b, err)
        }
    }
    {
        let (ch, err2) = r.read_byte()
        if err2 == nil {
            err = fmt::errorf("expected end of string, found %q", ch)
        } else if err2 != io::eof {
            err = err2
        }
    }
    return (f, b, err)
}

//go:linkname parse_float math/big.ParseFloat
// parse_float is like f.Parse(s, base) with f set to the given precision
// and rounding mode.
export function parse_float(s: string, base: integer, prec: uint, mode: RoundingMode) -> (&FloatValue, integer, Error) {
    return (&FloatValue {}).set_prec(prec).set_mode(mode).parse(s, base)
}

// FloatValue.scan is a support routine for `fmt::Scanner`; it sets z to the value of
// the scanned number. It accepts formats whose verbs are supported by
// `fmt::scan` for floating point values, which are:
// 'b' (binary), 'e', 'E', 'f', 'F', 'g' and 'G'.
// Scan doesn't handle ±Inf.
export function (mutable z: &FloatValue).scan(s: fmt::ScanState, ch: character) -> Error {
    s.skip_space()
    let (_, _, err) = z.scan_inner(ByteReader { scan_state: s }, 0)
    return err
}

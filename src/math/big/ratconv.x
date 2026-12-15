// Copyright 2015 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.
// This file implements rat-to-string conversion functions.

// X 0.0.2 — src/math/big/ratconv.x
module big

import errors
import fmt
import io
import strconv
import strings
import unsafe as _

//x:linkname rat_tok math/big.ratTok
function rat_tok(ch: character) -> boolean {
    return strings::contains_rune("+-/0123456789.eE", ch)
}

//x:linkname rat_zero math/big.ratZero
let mutable rat_zero: Rat

// Rat.scan is a support routine for fmt.Scanner. It accepts the formats
// 'e', 'E', 'f', 'F', 'g', 'G', and 'v'. All formats are equivalent.
export function (mutable z: &Rat).scan(s: fmt::ScanState, ch: character) -> Error {
    let (tok, err) = s.token(true, rat_tok)
    if err != nil {
        return err
    }
    if not strings::contains_rune("efgEFGv", ch) {
        return errors::new("Rat.Scan: invalid verb")
    }
    {
        let (_, ok) = z.set_string(tok as string)
        if not ok {
            return errors::new("Rat.Scan: invalid syntax")
        }
    }
    return nil
}

// Rat.set_string sets z to the value of s and returns z and a boolean indicating
// success. s can be given as a (possibly signed) fraction "a/b", or as a
// floating-point number optionally followed by an exponent.
// If a fraction is provided, both the dividend and the divisor may be a
// decimal integer or independently use a prefix of “0b”, “0” or “0o”,
// or “0x” (or their upper-case variants) to denote a binary, octal, or
// hexadecimal integer, respectively. The divisor may not be signed.
// If a floating-point number is provided, it may be in decimal form or
// use any of the same prefixes as above but for “0” to denote a non-decimal
// mantissa. A leading “0” is considered a decimal leading 0; it does not
// indicate octal representation in this case.
// An optional base-10 “e” or base-2 “p” (or their upper-case variants)
// exponent may be provided as well, except for hexadecimal floats which
// only accept an (optional) “p” exponent (because an “e” or “E” cannot
// be distinguished from a mantissa digit). If the exponent's absolute value
// is too large, the operation may fail.
// The entire string, not just a prefix, must be valid for success. If the
// operation failed, the value of z is undefined but the returned value is nil.
export function (mutable z: &Rat).set_string(s: string) -> (&Rat, boolean) {
    if s.length() == 0 {
        return (nil, false)
    }
    {
        let sep = strings::index(s, "/")
        if sep >= 0 {
            {
                let (_, ok) = z.a.set_string(s[..<sep], 0)
                if not ok {
                    return (nil, false)
                }
            }
            let mutable r = strings::new_reader(s[sep + 1..])
            let mutable err: Error = nil
            {
                (z.b.abs_field, _, _, err) = z.b.abs_field.scan_inner(r, 0, false)
                if err != nil {
                    return (nil, false)
                }
            }
            {
                (_, err) = r.read_byte()
                if err != io::eof {
                    return (nil, false)
                }
            }
            if z.b.abs_field.length() == 0 {
                return (nil, false)
            }
            return (z.norm(), true)
        }
    }
    let mutable r = strings::new_reader(s)
    let (neg, mutable err) = scan_sign(r)
    if err != nil {
        return (nil, false)
    }
    let mutable base: integer = 0
    let mutable fcount: integer = 0
    (z.a.abs_field, base, fcount, err) = z.a.abs_field.scan_inner(r, 0, true)
    if err != nil {
        return (nil, false)
    }
    let mutable exp: int64 = 0
    let mutable ebase: integer = 0
    (exp, ebase, err) = scan_exponent(r, true, true)
    if err != nil {
        return (nil, false)
    }
    {
        (_, err) = r.read_byte()
        if err != io::eof {
            return (nil, false)
        }
    }
    if z.a.abs_field.length() == 0 {
        return (z.norm(), true)
    }
    let mutable exp2: int64 = 0
    let mutable exp5: int64 = 0
    if fcount < 0 {
        let d = fcount as int64
        when base is {
            10 => {
                exp5 = d
                {
                    exp2 = d
                }
            }
            2 => {
                exp2 = d
            }
            8 => {
                exp2 = d * 3
            }
            16 => {
                exp2 = d * 4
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
    let mutable stk = get_stack()
    defer stk.free()
    if exp5 != 0 {
        let mutable n = exp5
        if n < 0 {
            n = -n
            if n < 0 {
                return (nil, false)
            }
        }
        if n > 1e6 {
            return (nil, false)
        }
        let pow5 = z.b.abs_field.exp_nn(stk, nat_five, (nil as Nat).set_word(n as Word), nil, false)
        if exp5 > 0 {
            z.a.abs_field = z.a.abs_field.mul_inner(stk, z.a.abs_field, pow5)
            z.b.abs_field = z.b.abs_field.set_word(1)
        } else {
            z.b.abs_field = pow5
        }
    } else {
        z.b.abs_field = z.b.abs_field.set_word(1)
    }
    if exp2 < -1e7 or exp2 > 1e7 {
        return (nil, false)
    }
    if exp2 > 0 {
        z.a.abs_field = z.a.abs_field.lsh(z.a.abs_field, exp2 as uint)
    } else if exp2 < 0 {
        z.b.abs_field = z.b.abs_field.lsh(z.b.abs_field, (-exp2) as uint)
    }
    z.a.neg_field = neg and z.a.abs_field.length() > 0
    return (z.norm(), true)
}

//x:linkname scan_exponent math/big.scanExponent
// scan_exponent scans the longest possible prefix of r representing a base 10
// (“e”, “E”) or a base 2 (“p”, “P”) exponent, if any. It returns the
// exponent, the exponent base (10 or 2), or a read or syntax error, if any.
// If sepOk is set, an underscore character “_” may appear between successive
// exponent digits; such underscores do not change the value of the exponent.
// Incorrect placement of underscores is reported as an error if there are no
// other errors. If sepOk is not set, underscores are not recognized and thus
// terminate scanning like any other character that is not a valid digit.
// exponent = ( "e" | "E" | "p" | "P" ) [ sign ] digits .
// sign     = "+" | "-" .
// digits   = digit { [ '_' ] digit } .
// digit    = "0" ... "9" .
// A base 2 exponent is only permitted if base2ok is set.
function scan_exponent(r: io::ByteScanner, base2ok: boolean, sep_ok: boolean) -> (int64, integer, Error) {
    let mutable exp: int64 = 0
    let mutable base: integer = 0
    let mutable err: Error = nil
    let (mutable ch, _re_0_1) = r.read_byte()
    err = _re_0_1
    if err != nil {
        if err == io::eof {
            err = nil
        }
        return (0, 10, err)
    }
    when ch is {
        'e' | 'E' => {
            base = 10
        }
        'p' | 'P' => {
            if base2ok {
                base = 2
                break
            }
            {
                r.unread_byte()
                return (0, 10, nil)
            }
        }
        _ => {
            r.unread_byte()
            return (0, 10, nil)
        }
    }
    let mutable digits: [byte] = nil
    (ch, err) = r.read_byte()
    if err == nil and (ch == '+' or ch == '-') {
        if ch == '-' {
            digits = digits.appending('-')
        }
        (ch, err) = r.read_byte()
    }
    let mutable prev = '.'
    let mutable inval_sep = false
    let mutable has_digits = false
    while err == nil {
        if '0' <= ch and ch <= '9' {
            digits = digits.appending(ch)
            prev = '0'
            has_digits = true
        } else if ch == '_' and sep_ok {
            if prev != '0' {
                inval_sep = true
            }
            prev = '_'
        } else {
            r.unread_byte()
            break
        }
        (ch, err) = r.read_byte()
    }
    if err == io::eof {
        err = nil
    }
    if err == nil and not has_digits {
        err = err_no_digits
    }
    if err == nil {
        (exp, err) = strconv::parse_int(digits as string, 10, 64)
    }
    if err == nil and (inval_sep or prev == '_') {
        err = err_inval_sep
    }
    return (exp, base, err)
}

// Rat.string returns a string representation of x in the form "a/b" (even if b == 1).
export function (mutable x: &Rat).string() -> string {
    return x.marshal(nil) as string
}

// Rat.marshal implements `Rat.string` returning a slice of bytes.
// It appends the string representation of x in the form "a/b" (even if b == 1) to buf,
// and returns the extended buffer.
function (mutable x: &Rat).marshal(mutable buf: [byte]) -> [byte] {
    buf = x.a.append(buf, 10)
    buf = buf.appending('/')
    if x.b.abs_field.length() != 0 {
        buf = x.b.append(buf, 10)
    } else {
        buf = buf.appending('1')
    }
    return buf
}

// Rat.rat_string returns a string representation of x in the form "a/b" if b != 1,
// and in the form "a" if b == 1.
export function (mutable x: &Rat).rat_string() -> string {
    if x.is_int() {
        return x.a.string()
    }
    return x.string()
}

// Rat.float_string returns a string representation of x in decimal form with prec
// digits of precision after the radix point. The last digit is rounded to
// nearest, with halves rounded away from zero.
export function (mutable x: &Rat).float_string(prec: integer) -> string {
    let mutable buf: [byte] = nil
    if x.is_int() {
        buf = x.a.append(buf, 10)
        if prec > 0 {
            buf = buf.appending('.')
            {
                let mutable i = prec
                while i > 0 {
                    buf = buf.appending('0')
                    i -= 1
                }
            }
        }
        return buf as string
    }
    let mutable stk = get_stack()
    defer stk.free()
    let (mutable q, mutable r) = (nil as Nat).div(stk, nil as Nat, x.a.abs_field, x.b.abs_field)
    let mutable p = nat_one
    if prec > 0 {
        p = (nil as Nat).exp_nn(stk, nat_ten, (nil as Nat).set_uint64(prec as uint64), nil, false)
    }
    r = r.mul_inner(stk, r, p)
    let (_re_1_0, mutable r2) = r.div(stk, nil as Nat, r, x.b.abs_field)
    r = _re_1_0
    r2 = r2.add(r2, r2)
    if x.b.abs_field.cmp(r2) <= 0 {
        r = r.add(r, nat_one)
        if r.cmp(p) >= 0 {
            q = (nil as Nat).add(q, nat_one)
            r = (nil as Nat).sub(r, p)
        }
    }
    if x.a.neg_field {
        buf = buf.appending('-')
    }
    buf = buf.extend(q.utoa(10))
    if prec > 0 {
        buf = buf.appending('.')
        let rs = r.utoa(10)
        {
            let mutable i = prec - rs.length()
            while i > 0 {
                buf = buf.appending('0')
                i -= 1
            }
        }
        buf = buf.extend(rs)
    }
    return buf as string
}

// Rat.float_prec returns the number n of non-repeating digits immediately
// following the decimal point of the decimal representation of x.
// The boolean result indicates whether a decimal representation of x
// with that many fractional digits is exact or rounded.
// Examples:
// x      n    exact    decimal representation n fractional digits
// 0      0    true     0
// 1      0    true     1
// 1/2    1    true     0.5
// 1/3    0    false    0       (0.333... rounded)
// 1/4    2    true     0.25
// 1/6    1    false    0.2     (0.166... rounded)
export function (mutable x: &Rat).float_prec() -> (integer, boolean) {
    let mutable stk = get_stack()
    defer stk.free()
    let d = x.denom().abs_field
    let mutable q: Nat = nil
    let p2 = d.trailing_zero_bits()
    q = q.rsh(d, p2)
    // Determine p5 by counting factors of 5.
    // Build a table starting with an initial power of 5,
    // and use repeated squaring until the factor doesn't
    // divide q anymore. Then use the table to determine
    // the power of 5 in q.
    const FP = 13
    let mutable tab: [Nat] = nil
    let mutable f = Nat { 1220703125 }
    let mutable t: Nat = nil
    let mutable r: Nat = nil
    loop {
        {
            (_, r) = t.div(stk, r, q, f)
            if r.length() != 0 {
                break
            }
        }
        tab = tab.appending(f)
        f = (nil as Nat).sqr(stk, f)
    }
    let mutable p5: uint = 0
    {
        let mutable i = tab.length() - 1
        while i >= 0 {
            {
                (t, r) = t.div(stk, r, q, tab[i])
                if r.length() == 0 {
                    p5 += FP * (1 << i)
                    q = q.set(t)
                }
            }
            i -= 1
        }
    }
    loop {
        {
            (t, r) = t.div(stk, r, q, nat_five)
            if r.length() != 0 {
                break
            }
        }
        p5 += 1
        q = q.set(t)
    }
    return (max(p2, p5) as integer, q.cmp(nat_one) == 0)
}

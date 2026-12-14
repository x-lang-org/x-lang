// Copyright 2009 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// Translated from go1.27.5 src/fmt/format.go
module fmt

import strconv
import unicode.utf8

const LDIGITS = "0123456789abcdefx"

const UDIGITS = "0123456789ABCDEFX"

const SIGNED = true

const UNSIGNED = false

// flags placed in a separate struct for easy clearing.
struct FmtFlags {
    wid_present: boolean,
    prec_present: boolean,
    minus: boolean,
    plus: boolean,
    sharp: boolean,
    space: boolean,
    zero: boolean,
    plus_v: boolean,
    sharp_v: boolean,
}

// A fmt is the raw formatter used by Printf etc.
// It prints into a buffer that must be set up separately.
struct Fmt {
    buf: &Buffer,
    fmt_flags: FmtFlags,
    wid: integer,
    prec: integer,
    intbuf: [byte; 68],
}

function (mutable f: &Fmt).clearflags() {
    f.fmt_flags = FmtFlags {}
    f.wid = 0
    f.prec = 0
}

function (mutable f: &Fmt).init(buf: &Buffer) {
    f.buf = buf
    f.clearflags()
}

// Fmt.write_padding generates n bytes of padding.
function (mutable f: &Fmt).write_padding(n: integer) {
    if n <= 0 {
        return
    }
    let mutable buf = *f.buf
    let old_len = buf.length()
    let new_len = old_len + n
    if new_len > buf.capacity() {
        buf = Buffer::with_length(buf.capacity() * 2 + n)
        buf.copy_from(*f.buf)
    }
    let mutable pad_byte = ' ' as byte
    if f.fmt_flags.zero and not f.fmt_flags.minus {
        pad_byte = '0' as byte
    }
    let mutable padding = buf[old_len..<new_len]
    for i in 0..<padding.length() {
        padding[i] = pad_byte
    }
    *f.buf = buf[..<new_len]
}

// Fmt.pad appends b to f.buf, padded on left (!f.minus) or right (f.minus).
function (mutable f: &Fmt).pad(b: [byte]) {
    if not f.fmt_flags.wid_present or f.wid == 0 {
        f.buf.write(b)
        return
    }
    let width = f.wid - utf8::rune_count(b)
    if not f.fmt_flags.minus {
        f.write_padding(width)
        f.buf.write(b)
    } else {
        f.buf.write(b)
        f.write_padding(width)
    }
}

// Fmt.pad_string appends s to f.buf, padded on left (!f.minus) or right (f.minus).
function (mutable f: &Fmt).pad_string(s: string) {
    if not f.fmt_flags.wid_present or f.wid == 0 {
        f.buf.write_string(s)
        return
    }
    let width = f.wid - utf8::rune_count_in_string(s)
    if not f.fmt_flags.minus {
        f.write_padding(width)
        f.buf.write_string(s)
    } else {
        f.buf.write_string(s)
        f.write_padding(width)
    }
}

// Fmt.fmt_boolean formats a boolean.
function (mutable f: &Fmt).fmt_boolean(v: boolean) {
    if v {
        f.pad_string("true")
    } else {
        f.pad_string("false")
    }
}

// Fmt.fmt_unicode formats a uint64 as "U+0078" or with f.sharp set as "U+0078 'x'".
function (mutable f: &Fmt).fmt_unicode(mutable u: uint64) {
    let mutable buf = f.intbuf[0..]
    let mutable prec = 4
    if f.fmt_flags.prec_present and f.prec > 4 {
        prec = f.prec
        let width = 2 + prec + 2 + utf8::UTF_MAX + 1
        if width > buf.length() {
            buf = ([byte])::with_length(width)
        }
    }
    let mutable i = buf.length()
    if f.fmt_flags.sharp and u <= utf8::MAX_RUNE and strconv::is_print(u as character) {
        i -= 1
        buf[i] = '\''
        i -= utf8::rune_len(u as character)
        utf8::encode_rune(buf[i..], u as character)
        i -= 1
        buf[i] = '\''
        i -= 1
        buf[i] = ' '
    }
    while u >= 16 {
        i -= 1
        buf[i] = UDIGITS[u & 0xF]
        prec -= 1
        u >>= 4
    }
    i -= 1
    buf[i] = UDIGITS[u]
    prec -= 1
    while prec > 0 {
        i -= 1
        buf[i] = '0'
        prec -= 1
    }
    i -= 1
    buf[i] = '+'
    i -= 1
    buf[i] = 'U'
    let old_zero = f.fmt_flags.zero
    f.fmt_flags.zero = false
    f.pad(buf[i..])
    f.fmt_flags.zero = old_zero
}

// Fmt.fmt_integer formats signed and unsigned integers.
function (mutable f: &Fmt).fmt_integer(mutable u: uint64, base: integer, is_signed: boolean, verb: character, digits: string) {
    let negative = is_signed and u as int64 < 0
    if negative {
        u = -u
    }
    let mutable buf = f.intbuf[0..]
    if f.fmt_flags.wid_present or f.fmt_flags.prec_present {
        let width = 3 + f.wid + f.prec
        if width > buf.length() {
            buf = ([byte])::with_length(width)
        }
    }
    let mutable prec = 0
    if f.fmt_flags.prec_present {
        prec = f.prec
        if prec == 0 and u == 0 {
            let old_zero = f.fmt_flags.zero
            f.fmt_flags.zero = false
            f.write_padding(f.wid)
            f.fmt_flags.zero = old_zero
            return
        }
    } else if f.fmt_flags.zero and not f.fmt_flags.minus and f.fmt_flags.wid_present {
        prec = f.wid
        if negative or f.fmt_flags.plus or f.fmt_flags.space {
            prec -= 1
        }
    }
    let mutable i = buf.length()
    when base is {
        10 => {
            while u >= 10 {
                i -= 1
                let next = u / 10
                buf[i] = ('0' + u - next * 10) as byte
                u = next
            }
        }
        16 => {
            while u >= 16 {
                i -= 1
                buf[i] = digits[u & 0xF]
                u >>= 4
            }
        }
        8 => {
            while u >= 8 {
                i -= 1
                buf[i] = ('0' + (u & 7)) as byte
                u >>= 3
            }
        }
        2 => {
            while u >= 2 {
                i -= 1
                buf[i] = ('0' + (u & 1)) as byte
                u >>= 1
            }
        }
        _ => {
            panic("fmt: unknown base; can't happen")
        }
    }
    i -= 1
    buf[i] = digits[u]
    while i > 0 and prec > buf.length() - i {
        i -= 1
        buf[i] = '0'
    }
    if f.fmt_flags.sharp {
        when base is {
            2 => {
                i -= 1
                buf[i] = 'b'
                i -= 1
                buf[i] = '0'
            }
            8 => {
                if buf[i] != '0' {
                    i -= 1
                    buf[i] = '0'
                }
            }
            16 => {
                i -= 1
                buf[i] = digits[16]
                i -= 1
                buf[i] = '0'
            }
        }
    }
    if verb == 'O' {
        i -= 1
        buf[i] = 'o'
        i -= 1
        buf[i] = '0'
    }
    if negative {
        i -= 1
        buf[i] = '-'
    } else if f.fmt_flags.plus {
        i -= 1
        buf[i] = '+'
    } else if f.fmt_flags.space {
        i -= 1
        buf[i] = ' '
    }
    let old_zero = f.fmt_flags.zero
    f.fmt_flags.zero = false
    f.pad(buf[i..])
    f.fmt_flags.zero = old_zero
}

// Fmt.truncate_string truncates the string s to the specified precision, if present.
function (f: &Fmt).truncate_string(s: string) -> string {
    if f.fmt_flags.prec_present {
        let mutable n = f.prec
        for (i, _) in s {
            n -= 1
            if n < 0 {
                return s[..<i]
            }
        }
    }
    return s
}

// Fmt.truncate truncates the byte slice b as a string of the specified precision, if present.
function (f: &Fmt).truncate(b: [byte]) -> [byte] {
    if f.fmt_flags.prec_present {
        let mutable n = f.prec
        {
            let mutable i = 0
            while i < b.length() {
                n -= 1
                if n < 0 {
                    return b[..<i]
                }
                let (_, wid) = utf8::decode_rune(b[i..])
                i += wid
            }
        }
    }
    return b
}

// Fmt.fmt_s formats a string.
function (mutable f: &Fmt).fmt_s(mutable s: string) {
    s = f.truncate_string(s)
    f.pad_string(s)
}

// Fmt.fmt_bs formats the byte slice b as if it was formatted as string with fmtS.
function (mutable f: &Fmt).fmt_bs(mutable b: [byte]) {
    b = f.truncate(b)
    f.pad(b)
}

// Fmt.fmt_sbx formats a string or byte slice as a hexadecimal encoding of its bytes.
function (mutable f: &Fmt).fmt_sbx(s: string, b: [byte], digits: string) {
    let mutable length = b.length()
    if b == nil {
        length = s.length()
    }
    if f.fmt_flags.prec_present and f.prec < length {
        length = f.prec
    }
    let mutable width = 2 * length
    if width > 0 {
        if f.fmt_flags.space {
            if f.fmt_flags.sharp {
                width *= 2
            }
            width += length - 1
        } else if f.fmt_flags.sharp {
            width += 2
        }
    } else {
        if f.fmt_flags.wid_present {
            f.write_padding(f.wid)
        }
        return
    }
    if f.fmt_flags.wid_present and f.wid > width and not f.fmt_flags.minus {
        f.write_padding(f.wid - width)
    }
    let mutable buf = *f.buf
    if f.fmt_flags.sharp {
        buf = buf.appending_all(['0', digits[16]])
    }
    let mutable c: byte = 0
    {
        let mutable i = 0
        while i < length {
            if f.fmt_flags.space and i > 0 {
                buf = buf.appending(' ')
                if f.fmt_flags.sharp {
                    buf = buf.appending_all(['0', digits[16]])
                }
            }
            if b != nil {
                c = b[i]
            } else {
                c = s[i]
            }
            buf = buf.appending_all([digits[c >> 4], digits[c & 0xF]])
            i += 1
        }
    }
    *f.buf = buf
    if f.fmt_flags.wid_present and f.wid > width and f.fmt_flags.minus {
        f.write_padding(f.wid - width)
    }
}

// Fmt.fmt_sx formats a string as a hexadecimal encoding of its bytes.
function (mutable f: &Fmt).fmt_sx(s: string, digits: string) {
    f.fmt_sbx(s, nil, digits)
}

// Fmt.fmt_bx formats a byte slice as a hexadecimal encoding of its bytes.
function (mutable f: &Fmt).fmt_bx(b: [byte], digits: string) {
    f.fmt_sbx("", b, digits)
}

// Fmt.fmt_q formats a string as a double-quoted, escaped Go string constant.
// If f.sharp is set a raw (backquoted) string may be returned instead
// if the string does not contain any control characters other than tab.
function (mutable f: &Fmt).fmt_q(mutable s: string) {
    s = f.truncate_string(s)
    if f.fmt_flags.sharp and strconv::can_backquote(s) {
        f.pad_string("`" + s + "`")
        return
    }
    let buf = f.intbuf[..<0]
    if f.fmt_flags.plus {
        f.pad(strconv::append_quote_to_ascii(buf, s))
    } else {
        f.pad(strconv::append_quote(buf, s))
    }
}

// Fmt.fmt_c formats an integer as a Unicode character.
// If the character is not valid Unicode, it will print '\ufffd'.
function (mutable f: &Fmt).fmt_c(c: uint64) {
    let mutable r = c as character
    if c > utf8::MAX_RUNE {
        r = utf8::RUNE_ERROR
    }
    let buf = f.intbuf[..<0]
    f.pad(utf8::append_rune(buf, r))
}

// Fmt.fmt_qc formats an integer as a single-quoted, escaped Go character constant.
// If the character is not valid Unicode, it will print '\ufffd'.
function (mutable f: &Fmt).fmt_qc(c: uint64) {
    let mutable r = c as character
    if c > utf8::MAX_RUNE {
        r = utf8::RUNE_ERROR
    }
    let buf = f.intbuf[..<0]
    if f.fmt_flags.plus {
        f.pad(strconv::append_quote_rune_to_ascii(buf, r))
    } else {
        f.pad(strconv::append_quote_rune(buf, r))
    }
}

// Fmt.fmt_float formats a float64. It assumes that verb is a valid format specifier
// for strconv.AppendFloat and therefore fits into a byte.
function (mutable f: &Fmt).fmt_float(v: float, size: integer, verb: character, mutable prec: integer) {
    if f.fmt_flags.prec_present {
        prec = f.prec
    }
    let mutable num = strconv::append_float(f.intbuf[..<1], v, verb as byte, prec, size)
    if num[1] == '-' or num[1] == '+' {
        num = num[1..]
    } else {
        num[0] = '+'
    }
    if f.fmt_flags.space and num[0] == '+' and not f.fmt_flags.plus {
        num[0] = ' '
    }
    if num[1] == 'I' or num[1] == 'N' {
        let old_zero = f.fmt_flags.zero
        f.fmt_flags.zero = false
        if num[1] == 'N' and not f.fmt_flags.space and not f.fmt_flags.plus {
            num = num[1..]
        }
        f.pad(num)
        f.fmt_flags.zero = old_zero
        return
    }
    if f.fmt_flags.sharp and verb != 'b' {
        let mutable digits = 0
        when verb is {
            'v' | 'g' | 'G' | 'x' => {
                digits = prec
                if digits == -1 {
                    digits = 6
                }
            }
        }
        let tail_buf: [byte; 6] = ([byte; 6])::zero()
        let mutable tail = tail_buf[..<0]
        let mutable has_decimal_point = false
        let mutable saw_nonzero_digit = false
        {
            let mutable i = 1
            while i < num.length() {
                when num[i] is {
                    '.' => {
                        has_decimal_point = true
                    }
                    'p' | 'P' => {
                        tail = tail.extend(num[i..])
                        num = num[..<i]
                    }
                    'e' | 'E' => {
                        if verb != 'x' and verb != 'X' {
                            tail = tail.extend(num[i..])
                            num = num[..<i]
                            break
                        }
                        {
                            if num[i] != '0' {
                                saw_nonzero_digit = true
                            }
                            if saw_nonzero_digit {
                                digits -= 1
                            }
                        }
                    }
                    _ => {
                        if num[i] != '0' {
                            saw_nonzero_digit = true
                        }
                        if saw_nonzero_digit {
                            digits -= 1
                        }
                    }
                }
                i += 1
            }
        }
        if not has_decimal_point {
            if num.length() == 2 and num[1] == '0' {
                digits -= 1
            }
            num = num.appending('.')
        }
        while digits > 0 {
            num = num.appending('0')
            digits -= 1
        }
        num = num.extend(tail)
    }
    if f.fmt_flags.plus or num[0] != '+' {
        if f.fmt_flags.zero and not f.fmt_flags.minus and f.fmt_flags.wid_present and f.wid > num.length() {
            f.buf.write_byte(num[0])
            f.write_padding(f.wid - num.length())
            f.buf.write(num[1..])
            return
        }
        f.pad(num)
        return
    }
    f.pad(num[1..])
}

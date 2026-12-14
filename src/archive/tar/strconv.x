// Copyright 2016 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// Translated from go1.27.5 src/archive/tar/strconv.go
module tar

import bytes
import fmt
import strconv
import strings
import time

// has_nul reports whether the NUL character exists within s.
function has_nul(s: string) -> boolean {
    return strings::contains(s, "\x00")
}

// is_ascii reports whether the input is an ASCII C-style string.
function is_ascii(s: string) -> boolean {
    for c in s {
        if c >= 0x80 or c == 0x00 {
            return false
        }
    }
    return true
}

// to_ascii converts the input to an ASCII C-style string.
// This is a best effort conversion, so invalid characters are dropped.
function to_ascii(s: string) -> string {
    if is_ascii(s) {
        return s
    }
    let mutable b = ([byte])::with_capacity(s.length())
    for c in s {
        if c < 0x80 and c != 0x00 {
            b = b.appending(c as byte)
        }
    }
    return b as string
}

struct Parser {
    err: Error,
}

struct Formatter {
    err: Error,
}

// Parser.parse_string parses bytes as a NUL-terminated C-style string.
// If a NUL byte is not found then the whole slice is returned as a string.
function (&Parser).parse_string(b: [byte]) -> string {
    {
        let i = bytes::index_byte(b, 0)
        if i >= 0 {
            return b[..<i] as string
        }
    }
    return b as string
}

// Formatter.format_string copies s into b, NUL-terminating if possible.
function (mutable f: &Formatter).format_string(mutable b: [byte], s: string) {
    if s.length() > b.length() {
        f.err = err_field_too_long
    }
    b.copy_from(s)
    if s.length() < b.length() {
        b[s.length()] = 0
    }
    if s.length() > b.length() and b[b.length() - 1] == '/' {
        let n = strings::trim_right(s[..<b.length() - 1], "/").length()
        b[n] = 0
    }
}

// fits_in_base256 reports whether x can be encoded into n bytes using base-256
// encoding. Unlike octal encoding, base-256 encoding does not require that the
// string ends with a NUL character. Thus, all n bytes are available for output.
// If operating in binary mode, this assumes strict GNU binary mode; which means
// that the first byte can only be either 0x80 or 0xff. Thus, the first byte is
// equivalent to the sign bit in two's complement form.
function fits_in_base256(n: integer, x: int64) -> boolean {
    let bin_bits = ((n - 1) as uint) * 8
    return n >= 9 or (x >= -1 << bin_bits and x < 1 << bin_bits)
}

// Parser.parse_numeric parses the input as being encoded in either base-256 or octal.
// This function may return negative numbers.
// If parsing fails or an integer overflow occurs, err will be set.
function (mutable p: &Parser).parse_numeric(b: [byte]) -> int64 {
    if b.length() > 0 and b[0] & 0x80 != 0 {
        let mutable inv: byte = 0
        if b[0] & 0x40 != 0 {
            inv = 0xff
        }
        let mutable x: uint64 = 0
        for (i, c) in b {
            c ^= inv
            if i == 0 {
                c &= 0x7f
            }
            if x >> 56 > 0 {
                p.err = err_header
                return 0
            }
            x = (x << 8) | (c as uint64)
        }
        if x >> 63 > 0 {
            p.err = err_header
            return 0
        }
        if inv == 0xff {
            return ~(x as int64)
        }
        return x as int64
    }
    return p.parse_octal(b)
}

// Formatter.format_numeric encodes x into b using base-8 (octal) encoding if possible.
// Otherwise it will attempt to use base-256 (binary) encoding.
function (mutable f: &Formatter).format_numeric(mutable b: [byte], mutable x: int64) {
    if fits_in_octal(b.length(), x) {
        f.format_octal(b, x)
        return
    }
    if fits_in_base256(b.length(), x) {
        {
            let mutable i = b.length() - 1
            while i >= 0 {
                b[i] = x as byte
                x >>= 8
                i -= 1
            }
        }
        b[0] |= 0x80
        return
    }
    f.format_octal(b, 0)
    f.err = err_field_too_long
}

function (mutable p: &Parser).parse_octal(mutable b: [byte]) -> int64 {
    b = bytes::trim(b, " \x00")
    if b.length() == 0 {
        return 0
    }
    let (x, perr) = strconv::parse_uint(p.parse_string(b), 8, 64)
    if perr != nil {
        p.err = err_header
    }
    return x as int64
}

function (mutable f: &Formatter).format_octal(b: [byte], mutable x: int64) {
    if not fits_in_octal(b.length(), x) {
        x = 0
        f.err = err_field_too_long
    }
    let mutable s = strconv::format_int(x, 8)
    {
        let n = b.length() - s.length() - 1
        if n > 0 {
            s = strings::repeat("0", n) + s
        }
    }
    f.format_string(b, s)
}

// fits_in_octal reports whether the integer x fits in a field n-bytes long
// using octal encoding with the appropriate NUL terminator.
function fits_in_octal(n: integer, x: int64) -> boolean {
    let oct_bits = ((n - 1) as uint) * 3
    return x >= 0 and (n >= 22 or x < 1 << oct_bits)
}

// parse_pax_time takes a string of the form %d.%d as described in the PAX
// specification. Note that this implementation allows for negative timestamps,
// which is allowed for by the PAX specification, but not always portable.
function parse_pax_time(s: string) -> (time::Time, Error) {
    const MAX_NANO_SECOND_DIGITS = 9
    let (ss, sn, _) = strings::cut(s, ".")
    let (secs, err) = strconv::parse_int(ss, 10, 64)
    if err != nil {
        return (time::Time {}, err_header)
    }
    if sn.length() == 0 {
        return (time::unix(secs, 0), nil)
    }
    let mutable nano_digits = ([byte; MAX_NANO_SECOND_DIGITS]) { '0', '0', '0', '0', '0', '0', '0', '0', '0' }
    for i in 0..<sn.length() {
        {
            let c = sn[i]
            when {
                c < '0' or c > '9' => {
                    return (time::Time {}, err_header)
                }
                i < nano_digits.length() => {
                    nano_digits[i] = c
                }
            }
        }
    }
    let (nsecs, _) = strconv::parse_int(nano_digits[..] as string, 10, 64)
    if ss.length() > 0 and ss[0] == '-' {
        return (time::unix(secs, -1 * nsecs), nil)
    }
    return (time::unix(secs, nsecs), nil)
}

// format_pax_time converts ts into a time of the form %d.%d as described in the
// PAX specification. This function is capable of negative timestamps.
function format_pax_time(ts: time::Time) -> string {
    let mutable secs = ts.unix()
    let mutable nsecs = ts.nanosecond()
    if nsecs == 0 {
        return strconv::format_int(secs, 10)
    }
    let mutable sign = ""
    if secs < 0 {
        sign = "-"
        secs = -(secs + 1)
        nsecs = -(nsecs - 1e9)
    }
    return strings::trim_right(fmt::sprintf("%s%d.%09d", sign, secs, nsecs), "0")
}

// parse_pax_record parses the input PAX record string into a key-value pair.
// If parsing is successful, it will slice off the currently read record and
// return the remainder as r.
function parse_pax_record(s: string) -> (string, string, string, Error) {
    let mutable k: string = ""
    let mutable v: string = ""
    let (n_str, rest, mutable ok) = strings::cut(s, " ")
    if not ok {
        return ("", "", s, err_header)
    }
    let (mutable n, perr) = strconv::parse_int(n_str, 10, 0)
    if perr != nil or n < 5 or n > s.length() as int64 {
        return ("", "", s, err_header)
    }
    n -= (n_str.length() + 1) as int64
    if n <= 0 {
        return ("", "", s, err_header)
    }
    let rec = rest[..<n - 1]
    let nl = rest[n - 1..<n]
    let rem = rest[n..]
    if nl != "\n" {
        return ("", "", s, err_header)
    }
    (k, v, ok) = strings::cut(rec, "=")
    if not ok {
        return ("", "", s, err_header)
    }
    if not valid_pax_record(k, v) {
        return ("", "", s, err_header)
    }
    return (k, v, rem, nil)
}

// format_pax_record formats a single PAX record, prefixing it with the
// appropriate length.
function format_pax_record(k: string, v: string) -> (string, Error) {
    if not valid_pax_record(k, v) {
        return ("", err_header)
    }
    const PADDING = 3
    let mutable size = k.length() + v.length() + PADDING
    size += strconv::itoa(size).length()
    let mutable record = strconv::itoa(size) + " " + k + "=" + v + "\n"
    if record.length() != size {
        size = record.length()
        record = strconv::itoa(size) + " " + k + "=" + v + "\n"
    }
    return (record, nil)
}

// valid_pax_record reports whether the key-value pair is valid where each
// record is formatted as:
// "%d %s=%s\n" % (size, key, value)
// Keys and values should be UTF-8, but the number of bad writers out there
// forces us to be more liberal.
// Thus, we only reject all keys with NUL, and only reject NULs in values
// for the PAX version of the USTAR string fields.
// The key must not contain an '=' character.
function valid_pax_record(k: string, v: string) -> boolean {
    if k == "" or strings::contains(k, "=") {
        return false
    }
    when k is {
        PAX_PATH | PAX_LINKPATH | PAX_UNAME | PAX_GNAME => {
            return not has_nul(v)
        }
        _ => {
            return not has_nul(k)
        }
    }
}

// Copyright 2009 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.
// Simple file i/o and string manipulation, to avoid
// depending on strconv and bufio and strings.

// Translated from go1.27.5 src/net/parse.go
module net

import internal.bytealg
import io
import os
import time

struct File {
    file: &os::File,
    data: [byte],
    at_eof: boolean,
}

function (mutable f: &File).close() {
    f.file.close()
}

function (mutable f: &File).get_line_from_data() -> (string, boolean) {
    let mutable s: string = ""
    let mutable ok: boolean = false
    let data = f.data
    let mutable i = 0
    {
        i = 0
        while i < data.length() {
            if data[i] == '\n' {
                s = data[0..<i] as string
                ok = true
                i += 1
                let n = data.length() - i
                data[0..].copy_from(data[i..])
                f.data = data[0..<n]
                return (s, ok)
            }
            i += 1
        }
    }
    if f.at_eof and f.data.length() > 0 {
        s = data as string
        f.data = f.data[0..<0]
        ok = true
    }
    return (s, ok)
}

function (mutable f: &File).read_line() -> (string, boolean) {
    let mutable s: string = ""
    let mutable ok: boolean = false
    {
        (s, ok) = f.get_line_from_data()
        if ok {
            return (s, ok)
        }
    }
    if f.data.length() < f.data.capacity() {
        let ln = f.data.length()
        let (n, err) = io::read_full(f.file, f.data[ln..<f.data.capacity()])
        if n >= 0 {
            f.data = f.data[0..<ln + n]
        }
        if err == io::eof or err == io::err_unexpected_eof {
            f.at_eof = true
        }
    }
    (s, ok) = f.get_line_from_data()
    return (s, ok)
}

function (mutable f: &File).stat() -> (time::Time, int64, Error) {
    let mutable err: Error = nil
    let mutable st: os::FileInfo = nil
    (st, err) = f.file.stat()
    if err != nil {
        return (time::Time {}, 0, err)
    }
    return (st.mod_time(), st.size(), nil)
}

function open(name: string) -> (&File, Error) {
    let (fd, err) = os::open(name)
    if err != nil {
        return (nil, err)
    }
    return (&File { file: fd, data: ([byte])::with_capacity(64 * 1024), at_eof: false }, nil)
}

function stat(name: string) -> (time::Time, int64, Error) {
    let mutable err: Error = nil
    let mutable st: os::FileInfo = nil
    (st, err) = os::stat(name)
    if err != nil {
        return (time::Time {}, 0, err)
    }
    return (st.mod_time(), st.size(), nil)
}

// Count occurrences in s of any bytes in t.
function count_any_byte(s: string, t: string) -> integer {
    let mutable n = 0
    {
        let mutable i = 0
        while i < s.length() {
            if bytealg::index_byte_string(t, s[i]) >= 0 {
                n += 1
            }
            i += 1
        }
    }
    return n
}

// Split s at any bytes in t.
function split_at_bytes(s: string, t: string) -> [string] {
    let mutable a = ([string])::with_length(1 + count_any_byte(s, t))
    let mutable n = 0
    let mutable last = 0
    {
        let mutable i = 0
        while i < s.length() {
            if bytealg::index_byte_string(t, s[i]) >= 0 {
                if last < i {
                    a[n] = s[last..<i]
                    n += 1
                }
                last = i + 1
            }
            i += 1
        }
    }
    if last < s.length() {
        a[n] = s[last..]
        n += 1
    }
    return a[0..<n]
}

function get_fields(s: string) -> [string] {
    return split_at_bytes(s, " \r\t\n")
}

// Bigger than we need, not too big to worry about overflow
const BIG = 0xFFFFFF

// Decimal to integer.
// Returns number, characters consumed, success.
function dtoi(s: string) -> (integer, integer, boolean) {
    let mutable n: integer = 0
    let mutable i: integer = 0
    n = 0
    {
        i = 0
        while i < s.length() and '0' <= s[i] and s[i] <= '9' {
            n = n * 10 + ((s[i] - '0') as integer)
            if n >= BIG {
                return (BIG, i, false)
            }
            i += 1
        }
    }
    if i == 0 {
        return (0, 0, false)
    }
    return (n, i, true)
}

// Hexadecimal to integer.
// Returns number, characters consumed, success.
function xtoi(s: string) -> (integer, integer, boolean) {
    let mutable n: integer = 0
    let mutable i: integer = 0
    n = 0
    {
        i = 0
        while i < s.length() {
            if '0' <= s[i] and s[i] <= '9' {
                n *= 16
                n += (s[i] - '0') as integer
            } else if 'a' <= s[i] and s[i] <= 'f' {
                n *= 16
                n += ((s[i] - 'a') as integer) + 10
            } else if 'A' <= s[i] and s[i] <= 'F' {
                n *= 16
                n += ((s[i] - 'A') as integer) + 10
            } else {
                break
            }
            if n >= BIG {
                return (0, i, false)
            }
            i += 1
        }
    }
    if i == 0 {
        return (0, i, false)
    }
    return (n, i, true)
}

// xtoi2 converts the next two hex digits of s into a byte.
// If s is longer than 2 bytes then the third byte must be e.
// If the first two bytes of s are not hex digits or the third byte
// does not match e, false is returned.
function xtoi2(s: string, e: byte) -> (byte, boolean) {
    if s.length() > 2 and s[2] != e {
        return (0, false)
    }
    let (n, ei, ok) = xtoi(s[..<2])
    return (n as byte, ok and ei == 2)
}

// has_upper_case tells whether the given string contains at least one upper-case.
function has_upper_case(s: string) -> boolean {
    for (i, _) in s {
        if 'A' <= s[i] and s[i] <= 'Z' {
            return true
        }
    }
    return false
}

// lower_ascii_bytes makes x ASCII lowercase in-place.
function lower_ascii_bytes(mutable x: [byte]) {
    for (i, b) in x {
        if 'A' <= b and b <= 'Z' {
            x[i] += 'a' - 'A'
        }
    }
}

// lower_ascii returns the ASCII lowercase version of b.
function lower_ascii(b: byte) -> byte {
    if 'A' <= b and b <= 'Z' {
        return b + 'a' - 'A'
    }
    return b
}

// trim_space returns x without any leading or trailing ASCII whitespace.
function trim_space(mutable x: string) -> string {
    while x.length() > 0 and is_space(x[0]) {
        x = x[1..]
    }
    while x.length() > 0 and is_space(x[x.length() - 1]) {
        x = x[..<x.length() - 1]
    }
    return x
}

// is_space reports whether b is an ASCII space character.
function is_space(b: byte) -> boolean {
    return b == ' ' or b == '\t' or b == '\n' or b == '\r'
}

// remove_comment returns line, removing any '#' byte and any following
// bytes.
function remove_comment(line: string) -> string {
    {
        let i = bytealg::index_byte_string(line, '#')
        if i != -1 {
            return line[..<i]
        }
    }
    return line
}

// foreach_field runs fn on each non-empty run of non-space bytes in x.
// It returns the first non-nil error returned by fn.
function foreach_field(mutable x: string, fn: (string) -> Error) -> Error {
    x = trim_space(x)
    while x.length() > 0 {
        let sp = bytealg::index_byte_string(x, ' ')
        if sp == -1 {
            return fn(x)
        }
        {
            let field = trim_space(x[..<sp])
            if field.length() > 0 {
                {
                    let err = fn(field)
                    if err != nil {
                        return err
                    }
                }
            }
        }
        x = trim_space(x[sp + 1..])
    }
    return nil
}

// strings_has_suffix_fold reports whether s ends in suffix,
// ASCII-case-insensitively.
function strings_has_suffix_fold(s: string, suffix: string) -> boolean {
    return s.length() >= suffix.length() and strings_equal_fold(s[s.length() - suffix.length()..], suffix)
}

// strings_equal_fold is strings.EqualFold, ASCII only. It reports whether s and t
// are equal, ASCII-case-insensitively.
function strings_equal_fold(s: string, t: string) -> boolean {
    if s.length() != t.length() {
        return false
    }
    {
        let mutable i = 0
        while i < s.length() {
            if lower_ascii(s[i]) != lower_ascii(t[i]) {
                return false
            }
            i += 1
        }
    }
    return true
}

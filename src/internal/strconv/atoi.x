// Copyright 2009 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// Translated from go1.27.5 src/internal/strconv/atoi.go
module strconv

// lower(c) is a lower-case letter if and only if
// c is either that lower-case letter or the equivalent upper-case letter.
// Instead of writing c == 'x' || c == 'X' one can write lower(c) == 'x'.
// Note that lower of non-letters can produce other non-letters.
function lower(c: byte) -> byte {
    return c | ('x' - 'X')
}

export type ErrorValue = integer

export const ERR_RANGE: ErrorValue = 1

export const ERR_SYNTAX: ErrorValue = 2

export const ERR_BASE: ErrorValue = 3

export const ERR_BIT_SIZE: ErrorValue = 4

export function (e: ErrorValue).error() -> string {
    when e is {
        ERR_RANGE => {
            return "value out of range"
        }
        ERR_SYNTAX => {
            return "invalid syntax"
        }
        ERR_BASE => {
            return "invalid base"
        }
        ERR_BIT_SIZE => {
            return "invalid bit size"
        }
    }
    return "unknown error"
}

const INT_SIZE_inner = 32 << (~(0 as uint) >> 63)

// INT_SIZE is the size in bits of an int or uint value.
export const INT_SIZE = INT_SIZE_inner

// parse_uint is like `parse_int` but for unsigned numbers.
// A sign prefix is not permitted.
export function parse_uint(mutable s: string, mutable base: integer, mutable bit_size: integer) -> (uint64, Error) {
    const FN_PARSE_UINT = "ParseUint"
    if s == "" {
        return (0, ERR_SYNTAX)
    }
    let base0 = base == 0
    let s0 = s
    when {
        2 <= base and base <= 36 => {
        }
        base == 0 => {
            base = 10
            if s[0] == '0' {
                when {
                    s.length() >= 3 and lower(s[1]) == 'b' => {
                        base = 2
                        s = s[2..]
                    }
                    s.length() >= 3 and lower(s[1]) == 'o' => {
                        base = 8
                        s = s[2..]
                    }
                    s.length() >= 3 and lower(s[1]) == 'x' => {
                        base = 16
                        s = s[2..]
                    }
                    _ => {
                        base = 8
                        s = s[1..]
                    }
                }
            }
        }
        _ => {
            return (0, ERR_BASE)
        }
    }
    if bit_size == 0 {
        bit_size = INT_SIZE
    } else if bit_size < 0 or bit_size > 64 {
        return (0, ERR_BIT_SIZE)
    }
    // Cutoff is the smallest number such that cutoff*base > maxUint64.
    // Use compile-time constants for common cases.
    const MAX_UINT64 = (1 << 64) - 1
    let mutable cutoff: uint64 = 0
    when base is {
        10 => {
            cutoff = MAX_UINT64 / 10 + 1
        }
        16 => {
            cutoff = MAX_UINT64 / 16 + 1
        }
        _ => {
            cutoff = MAX_UINT64 / (base as uint64) + 1
        }
    }
    let max_val = ((1 as uint64) << (bit_size as uint)) - 1
    let mutable underscores = false
    let mutable n: uint64 = 0
    for c in s as [byte] {
        let mutable d: byte = 0
        when {
            c == '_' and base0 => {
                underscores = true
                continue
            }
            '0' <= c and c <= '9' => {
                d = c - '0'
            }
            'a' <= lower(c) and lower(c) <= 'z' => {
                d = lower(c) - 'a' + 10
            }
            _ => {
                return (0, ERR_SYNTAX)
            }
        }
        if d >= base as byte {
            return (0, ERR_SYNTAX)
        }
        if n >= cutoff {
            return (max_val, ERR_RANGE)
        }
        n *= base as uint64
        let n1 = n + (d as uint64)
        if n1 < n or n1 > max_val {
            return (max_val, ERR_RANGE)
        }
        n = n1
    }
    if underscores and not underscore_ok(s0) {
        return (0, ERR_SYNTAX)
    }
    return (n, nil)
}

// parse_int interprets a string s in the given base (0, 2 to 36) and
// bit size (0 to 64) and returns the corresponding value i.
// The string may begin with a leading sign: "+" or "-".
// If the base argument is 0, the true base is implied by the string's
// prefix following the sign (if present): 2 for "0b", 8 for "0" or "0o",
// 16 for "0x", and 10 otherwise. Also, for argument base 0 only,
// underscore characters are permitted as defined by the Go syntax for
// [integer literals].
// The bitSize argument specifies the integer type
// that the result must fit into. Bit sizes 0, 8, 16, 32, and 64
// correspond to int, int8, int16, int32, and int64.
// If bitSize is below 0 or above 64, an error is returned.
// The errors that ParseInt returns have concrete type `&NumError`
// and include err.Num = s. If s is empty or contains invalid
// digits, err.Err = `ERR_SYNTAX` and the returned value is 0;
// if the value corresponding to s cannot be represented by a
// signed integer of the given size, err.Err = `ERR_RANGE` and the
// returned value is the maximum magnitude integer of the
// appropriate bitSize and sign.
// [integer literals]: https://go.dev/ref/spec#Integer_literals
export function parse_int(mutable s: string, base: integer, mutable bit_size: integer) -> (int64, Error) {
    let mutable err: Error = nil
    const FN_PARSE_INT = "ParseInt"
    if s == "" {
        return (0, ERR_SYNTAX)
    }
    let mutable neg = false
    when s[0] is {
        '+' => {
            s = s[1..]
        }
        '-' => {
            s = s[1..]
            neg = true
        }
    }
    let mutable un: uint64 = 0
    (un, err) = parse_uint(s, base, bit_size)
    if err != nil and err != ERR_RANGE {
        return (0, err)
    }
    if bit_size == 0 {
        bit_size = INT_SIZE
    }
    let cutoff = (1 << ((bit_size - 1) as uint)) as uint64
    if not neg and un >= cutoff {
        return ((cutoff - 1) as int64, ERR_RANGE)
    }
    if neg and un > cutoff {
        return (-(cutoff as int64), ERR_RANGE)
    }
    let mutable n = un as int64
    if neg {
        n = -n
    }
    return (n, nil)
}

// atoi is equivalent to ParseInt(s, 10, 0), converted to type int.
export function atoi(mutable s: string) -> (integer, Error) {
    const FN_ATOI = "Atoi"
    let s_len = s.length()
    if (INT_SIZE_inner == 32 and 0 < s_len and s_len < 10) or (INT_SIZE_inner == 64 and 0 < s_len and s_len < 19) {
        let s0 = s
        if s[0] == '-' or s[0] == '+' {
            s = s[1..]
            if s.length() < 1 {
                return (0, ERR_SYNTAX)
            }
        }
        let mutable n = 0
        for ch in s as [byte] {
            ch -= '0'
            if ch > 9 {
                return (0, ERR_SYNTAX)
            }
            n = n * 10 + (ch as integer)
        }
        if s0[0] == '-' {
            n = -n
        }
        return (n, nil)
    }
    let (i64, err) = parse_int(s, 10, 0)
    return (i64 as integer, err)
}

// underscore_ok reports whether the underscores in s are allowed.
// Checking them in this one function lets all the parsers skip over them simply.
// Underscore must appear only between digits or between a base prefix and a digit.
function underscore_ok(mutable s: string) -> boolean {
    let mutable saw = '^'
    let mutable i = 0
    if s.length() >= 1 and (s[0] == '-' or s[0] == '+') {
        s = s[1..]
    }
    let mutable hex = false
    if s.length() >= 2 and s[0] == '0' and (lower(s[1]) == 'b' or lower(s[1]) == 'o' or lower(s[1]) == 'x') {
        i = 2
        saw = '0'
        hex = lower(s[1]) == 'x'
    }
    while i < s.length() {
        if ('0' <= s[i] and s[i] <= '9') or (hex and 'a' <= lower(s[i]) and lower(s[i]) <= 'f') {
            saw = '0'
            i += 1
            continue
        }
        if s[i] == '_' {
            if saw != '0' {
                return false
            }
            saw = '_'
            i += 1
            continue
        }
        if saw == '_' {
            return false
        }
        saw = '!'
        i += 1
    }
    return saw != '_'
}

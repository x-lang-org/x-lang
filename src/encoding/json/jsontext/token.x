// Copyright 2020 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.
//go:build goexperiment.jsonv2

// Translated from go1.27.5 src/encoding/json/jsontext/token.go
module jsontext

import bytes
import errors
import math
import strconv
import encoding.json.internal.jsonflags
import encoding.json.internal.jsonwire

const MAX_INT64 = math::MAX_INT64

const MIN_INT64 = math::MIN_INT64

const MAX_UINT64 = math::MAX_UINT64

const MIN_UINT64 = 0

const INVALID_TOKEN_PANIC = "invalid jsontext.Token; it has been voided by a subsequent json.Decoder call"

let err_invalid_token = errors::new("invalid jsontext.Token")

// Token represents a lexical JSON token, which may be one of the following:
// - a JSON literal (i.e., null, true, or false)
// - a JSON string (e.g., "hello, world!")
// - a JSON number (e.g., 123.456)
// - a begin or end delimiter for a JSON object (i.e., { or } )
// - a begin or end delimiter for a JSON array (i.e., [ or ] )
// A Token cannot represent entire array or object values, while a `Value` can.
// There is no Token to represent commas and colons since
// these structural tokens can be inferred from the surrounding context.
// A Token stores data in one of two forms:
// - As raw JSON text: backed by the internal buffer of the `Decoder`
// and only ever produced by `Decoder.read_token`.
// Such a token is only valid until the next call to any method on that
// `Decoder` (e.g., `Decoder.peek_kind`, `Decoder.read_token`,
// `Decoder.read_value`, or `Decoder.skip_value`).
// Call `Token.clone` to copy the raw text into an independent allocation
// that persists beyond subsequent `Decoder` calls.
// - As a typed Go value: a self-contained representation produced by
// the constructor functions (e.g., `string_val`, `int_val`, `uint_val`, `float_val`).
// Such tokens are valid indefinitely and do not need to be cloned.
export struct Token {
    non_comparable: NonComparable,
    raw: &DecodeBuffer,
    str: string,
    num: uint64,
}

export let null: Token = raw_token("null")

export let false_val: Token = raw_token("false")

export let true_val: Token = raw_token("true")

export let begin_object: Token = raw_token("{")

export let end_object: Token = raw_token("}")

export let begin_array: Token = raw_token("[")

export let end_array: Token = raw_token("]")

let zero_string: Token = raw_token("\"\"")

let zero_number: Token = raw_token("0")

let nan_string: Token = string_val("NaN")

let pinf_string: Token = string_val("Infinity")

let ninf_string: Token = string_val("-Infinity")

function raw_token(s: string) -> Token {
    return Token { raw: &DecodeBuffer { buf: s as [byte], prev_start: 0, prev_end: s.length() } }
}

// bool_val constructs a Token representing a JSON boolean.
export function bool_val(b: boolean) -> Token {
    if b {
        return true_val
    }
    return false_val
}

// string_val constructs a Token representing a JSON string.
// The provided string should contain valid UTF-8, otherwise invalid characters
// may be mangled as the Unicode replacement character.
export function string_val(s: string) -> Token {
    if s.length() == 0 {
        return zero_string
    }
    return Token { str: s }
}

// float32_val constructs a Token representing a JSON number as
// a 32-bit floating-point number formatted according to
// ECMA-262, 10th edition, section 7.1.12.1,
// with the exception that -0 is still formatted as -0.
// The values NaN, +Inf, and -Inf will be represented
// as a JSON string with the values "NaN", "Infinity", and "-Infinity".
// Note that most JSON libraries and standards assume that JSON numbers
// are 64-bit floating-point numbers. Use of 32-bit precision should
// only be used if the corresponding decoder knows that
// this JSON number token is expected to only have 32-bit precision.
// For all other situations, prefer using the `float_val` constructor instead.
export function float32_val(n: float32) -> Token {
    if n != 0 and not math::is_nan(n as float) and not math::is_inf(n as float, 0) {
        return Token { str: "F", num: math::float32bits(n) as uint64 }
    }
    return float_val(n as float)
}

// float_val constructs a Token representing a JSON number as
// a 64-bit floating-point number formatted according to
// ECMA-262, 10th edition, section 7.1.12.1 and RFC 8785, section 3.2.2.3.
// with the exception that -0 is still formatted as -0.
// The values NaN, +Inf, and -Inf will be represented
// as a JSON string with the values "NaN", "Infinity", and "-Infinity".
export function float_val(n: float) -> Token {
    when {
        math::float64bits(n) == 0 => {
            return zero_number
        }
        math::is_nan(n) => {
            return nan_string
        }
        math::is_inf(n, +1) => {
            return pinf_string
        }
        math::is_inf(n, -1) => {
            return ninf_string
        }
    }
    return Token { str: "f", num: math::float64bits(n) }
}

// int_val constructs a Token representing a JSON number from an int64.
export function int_val(n: int64) -> Token {
    if n == 0 {
        return zero_number
    }
    return Token { str: "i", num: n as uint64 }
}

// uint_val constructs a Token representing a JSON number from a uint64.
export function uint_val(n: uint64) -> Token {
    if n == 0 {
        return zero_number
    }
    return Token { str: "u", num: n as uint64 }
}

// Token.clone returns a copy of the token with a value that is not backed by the
// `Decoder` buffer and therefore remains valid past subsequent `Decoder` calls.
// It has no effect on tokens produced by constructor functions,
// since those are already self-contained.
export function (t: Token).clone() -> Token {
    {
        let mutable raw = t.raw
        if raw != nil {
            if t.raw.prev_start == 0 {
                when t.raw is {
                    null.raw => {
                        return null
                    }
                    false_val.raw => {
                        return false_val
                    }
                    true_val.raw => {
                        return true_val
                    }
                    begin_object.raw => {
                        return begin_object
                    }
                    end_object.raw => {
                        return end_object
                    }
                    begin_array.raw => {
                        return begin_array
                    }
                    end_array.raw => {
                        return end_array
                    }
                }
            }
            if raw.previous_offset_start() as uint64 != t.num {
                panic(INVALID_TOKEN_PANIC)
            }
            let buf = bytes::clone(raw.previous_buffer())
            return Token { raw: &DecodeBuffer { buf: buf, prev_start: 0, prev_end: buf.length() } }
        }
    }
    return t
}

// Token.bool returns the value for a JSON boolean.
// It panics if the token kind is not a JSON boolean.
export function (t: Token).bool() -> boolean {
    when t.raw is {
        true_val.raw => {
            return true
        }
        false_val.raw => {
            return false
        }
        _ => {
            panic("invalid JSON token kind: " + t.kind().string())
        }
    }
}

// Token.append_string appends a JSON string to dst and returns it.
// It panics if t is not a JSON string.
function (t: Token).append_string(dst: [byte], flags: &jsonflags::Flags) -> ([byte], Error) {
    {
        let mutable raw = t.raw
        if raw != nil {
            let buf = raw.previous_buffer()
            if buf[0] as Kind == '"' {
                if jsonwire::consume_simple_string(buf) == buf.length() {
                    return (dst.extend(buf), nil)
                }
                let (dst, _, err) = jsonwire::reformat_string(dst, buf, flags)
                return (dst, err)
            }
        } else if t.str.length() != 0 and t.num == 0 {
            return jsonwire::append_quote(dst, t.str as [byte], flags)
        }
    }
    panic("invalid JSON token kind: " + t.kind().string())
}

// Token.string returns the unescaped string value for a JSON string.
// For other JSON kinds, this returns the raw JSON representation.
export function (t: Token).string() -> string {
    let (s, b) = t.string_inner()
    if b.length() > 0 {
        return b as string
    }
    return s
}

function (t: Token).string_inner() -> (string, [byte]) {
    {
        let mutable raw = t.raw
        if raw != nil {
            if raw.previous_offset_start() as uint64 != t.num {
                panic(INVALID_TOKEN_PANIC)
            }
            let buf = raw.previous_buffer()
            if buf[0] == '"' {
                let is_verbatim = jsonwire::consume_simple_string(buf) == buf.length()
                return ("", jsonwire::unquote_may_copy(buf, is_verbatim))
            }
            return ("", buf)
        }
    }
    if t.str.length() != 0 and t.num == 0 {
        return (t.str, nil)
    }
    if t.num > 0 {
        when t.str[0] is {
            'F' => {
                return (jsonwire::append_float(nil, math::float32frombits(t.num as uint32) as float, 32) as string, nil)
            }
            'f' => {
                return (jsonwire::append_float(nil, math::float64frombits(t.num as uint64) as float, 64) as string, nil)
            }
            'i' => {
                return (strconv::format_int(t.num as int64, 10), nil)
            }
            'u' => {
                return (strconv::format_uint(t.num as uint64, 10), nil)
            }
        }
    }
    return ("<invalid jsontext.Token>", nil)
}

// Token.append_number appends a JSON number to dst and returns it.
// It panics if t is not a JSON number.
function (t: Token).append_number(dst: [byte], flags: &jsonflags::Flags) -> ([byte], Error) {
    {
        let mutable raw = t.raw
        if raw != nil {
            let buf = raw.previous_buffer()
            if (buf[0] as Kind).normalize() == '0' {
                let (dst, _, err) = jsonwire::reformat_number(dst, buf, flags)
                return (dst, err)
            }
        } else if t.num != 0 {
            when t.str[0] is {
                'F' => {
                    return (jsonwire::append_float(dst, math::float32frombits(t.num as uint32) as float, 32), nil)
                }
                'f' => {
                    return (jsonwire::append_float(dst, math::float64frombits(t.num as uint64) as float, 64), nil)
                }
                'i' => {
                    return (strconv::append_int(dst, t.num as int64, 10), nil)
                }
                'u' => {
                    return (strconv::append_uint(dst, t.num as uint64, 10), nil)
                }
            }
        }
    }
    panic("invalid JSON token kind: " + t.kind().string())
}

// Token.float32 returns the floating-point value for a JSON number
// parsed according to 32 bits of precision.
// If the JSON number is outside the representable range of a float32,
// it returns +Inf or -Inf along with an error
// that matches `strconv::err_range` according to `errors::is`.
// It returns a NaN, +Inf, or -Inf value for any JSON string
// with the values "NaN", "Infinity", or "-Infinity".
// It panics if the token kind is not a JSON number
// or a JSON string with the aforementioned values.
// Note that most JSON libraries and standards assume that JSON numbers
// are 64-bit floating-point numbers.
// This method should only be used if the caller knows
// from other context that this token is a JSON number
// formatted only to 32 bits of precision (such as being encoded
// using the `float32_val` constructor). For all other situations,
// prefer using the `Token.float` accessor instead.
export function (t: Token).float32() -> (float32, Error) {
    let (f, err) = t.float_inner(32)
    return (f as float32, err)
}

// Token.float returns the floating-point value for a JSON number
// parsed according to 64 bits of precision.
// If the JSON number is outside the representable range of a float64,
// it returns +Inf or -Inf along with an error
// that matches `strconv::err_range` according to `errors::is`.
// It returns a NaN, +Inf, or -Inf value for any JSON string
// with the values "NaN", "Infinity", or "-Infinity".
// It panics if the token kind is not a JSON number
// or a JSON string with the aforementioned values.
export function (t: Token).float() -> (float, Error) {
    let (f, err) = t.float_inner(64)
    return (f as float, err)
}

function (t: Token).float_inner(bits: integer) -> (float, Error) {
    {
        let mutable raw = t.raw
        if raw != nil {
            if raw.previous_offset_start() as uint64 != t.num {
                panic(INVALID_TOKEN_PANIC)
            }
            let buf = raw.previous_buffer()
            if (buf[0] as Kind).normalize() == '0' {
                let (fv, mutable err) = strconv::parse_float(buf as string, bits)
                if err != nil {
                    err = &NumError { accessor: "Float", value: t.string(), err: errors::unwrap(err) }
                }
                return (fv, err)
            }
        } else if t.num != 0 {
            when t.str[0] is {
                'F' => {
                    return (math::float32frombits(t.num as uint32) as float, nil)
                }
                'f' => {
                    let f64 = math::float64frombits(t.num as uint64) as float
                    if bits == 32 and not math::is_inf(f64, 0) and math::is_inf(f64 as float32 as float, 0) {
                        return (f64, &NumError { accessor: "Float", value: t.string(), err: strconv::err_range })
                    }
                    return (f64, nil)
                }
                'i' => {
                    return (t.num as int64 as float, nil)
                }
                'u' => {
                    return (t.num as uint64 as float, nil)
                }
            }
        }
    }
    if t.kind() == '"' {
        when t.string() is {
            "NaN" => {
                return (math::nan(), nil)
            }
            "Infinity" => {
                return (math::inf(+1), nil)
            }
            "-Infinity" => {
                return (math::inf(-1), nil)
            }
        }
    }
    panic("invalid JSON token kind: " + t.kind().string())
}

// Token.int returns the signed integer value for a JSON number.
// It reports an error that matches `strconv::err_syntax` according to `errors::is`
// if the JSON number does not match the restricted grammar of just a signed integer.
// It reports an error that matches `strconv::err_range` according to `errors::is`
// if the JSON number is a signed integer, but outside the range of an int64.
// Even if an error is reported, a reasonable value is still returned.
// The fractional component of any number is ignored (truncation toward zero).
// Any number beyond the representation of an int64 will be saturated
// to the closest representable value.
// It panics if the token kind is not a JSON number.
export function (t: Token).int() -> (int64, Error) {
    {
        let mutable raw = t.raw
        if raw != nil {
            if raw.previous_offset_start() as uint64 != t.num {
                panic(INVALID_TOKEN_PANIC)
            }
            let buf = raw.previous_buffer()
            if buf.length() > 0 and buf[0] == '-' {
                {
                    let (abs, ok) = jsonwire::parse_uint(buf["-".length()..])
                    when {
                        abs > -MIN_INT64 => {
                            return (MIN_INT64, &NumError { accessor: "Int", value: t.string(), err: strconv::err_range })
                        }
                        ok => {
                            return (-1 * (abs as int64), nil)
                        }
                    }
                }
            } else {
                {
                    let (abs, ok) = jsonwire::parse_uint(buf)
                    when {
                        abs > +MAX_INT64 => {
                            return (MAX_INT64, &NumError { accessor: "Int", value: t.string(), err: strconv::err_range })
                        }
                        ok => {
                            return (+1 * (abs as int64), nil)
                        }
                    }
                }
            }
            if (buf[0] as Kind).normalize() == '0' {
                let (f64, _) = strconv::parse_float(buf as string, 64)
                return (f64toi64(f64), &NumError { accessor: "Int", value: t.string(), err: strconv::err_syntax })
            }
        } else if t.num != 0 {
            when t.str[0] is {
                'i' => {
                    return (t.num as int64, nil)
                }
                'u' => {
                    if t.num > MAX_INT64 {
                        return (MAX_INT64, &NumError { accessor: "Int", value: t.string(), err: strconv::err_range })
                    }
                    return (t.num as int64, nil)
                }
                'f' | 'F' => {
                    let mutable f64 = math::float64frombits(t.num as uint64) as float
                    if t.str[0] == 'F' {
                        f64 = math::float32frombits(t.num as uint32) as float
                    }
                    {
                        let i64 = f64toi64(f64)
                        when {
                            math::is_nan(f64) | math::trunc(f64) != f64 => {
                                return (i64, &NumError { accessor: "Int", value: t.string(), err: strconv::err_syntax })
                            }
                            (i64 == MIN_INT64 and f64 < MIN_INT64) or (i64 == MAX_INT64 and f64 > MAX_INT64) => {
                                return (i64, &NumError { accessor: "Int", value: t.string(), err: strconv::err_range })
                            }
                            _ => {
                                return (i64, nil)
                            }
                        }
                    }
                }
            }
        }
    }
    panic("invalid JSON token kind: " + t.kind().string())
}

function f64toi64(f64: float) -> int64 {
    when {
        math::is_nan(f64) => {
            return 0
        }
        f64 >= MAX_INT64 + 1 => {
            return MAX_INT64
        }
        f64 < MIN_INT64 => {
            return MIN_INT64
        }
        _ => {
            return f64 as int64
        }
    }
}

// Token.uint returns the unsigned integer value for a JSON number.
// It reports an error that matches `strconv::err_syntax` if the JSON number
// does not match the restricted grammar of just an unsigned integer.
// It reports an error that matches `strconv::err_range` if the JSON number
// is an unsigned integer, but outside the representable range of a uint64.
// Even if an error is reported, a reasonable value is still returned.
// The fractional component of any number is ignored (truncation toward zero).
// Any number beyond the representation of a uint64 will be saturated
// to the closest representable value.
// It panics if the token kind is not a JSON number.
export function (t: Token).uint() -> (uint64, Error) {
    {
        let mutable raw = t.raw
        if raw != nil {
            if raw.previous_offset_start() as uint64 != t.num {
                panic(INVALID_TOKEN_PANIC)
            }
            let buf = raw.previous_buffer()
            {
                let (abs, ok) = jsonwire::parse_uint(buf)
                when {
                    ok => {
                        return (abs, nil)
                    }
                    abs == MAX_UINT64 => {
                        return (MAX_UINT64, &NumError { accessor: "Uint", value: t.string(), err: strconv::err_range })
                    }
                }
            }
            if (buf[0] as Kind).normalize() == '0' {
                let (f64, _) = strconv::parse_float(buf as string, 64)
                return (f64tou64(f64), &NumError { accessor: "Uint", value: t.string(), err: strconv::err_syntax })
            }
        } else if t.num != 0 {
            when t.str[0] is {
                'u' => {
                    return (t.num, nil)
                }
                'i' => {
                    if t.num as int64 < MIN_UINT64 {
                        return (MIN_UINT64, &NumError { accessor: "Uint", value: t.string(), err: strconv::err_syntax })
                    }
                    return (t.num as int64 as uint64, nil)
                }
                'f' | 'F' => {
                    let mutable f64 = math::float64frombits(t.num as uint64) as float
                    if t.str[0] == 'F' {
                        f64 = math::float32frombits(t.num as uint32) as float
                    }
                    {
                        let u64 = f64tou64(f64)
                        when {
                            math::is_nan(f64) | math::trunc(f64) != f64 | math::signbit(f64) => {
                                return (u64, &NumError { accessor: "Uint", value: t.string(), err: strconv::err_syntax })
                            }
                            (u64 == MIN_UINT64 and f64 < MIN_UINT64) or (u64 == MAX_UINT64 and f64 > MAX_UINT64) => {
                                return (u64, &NumError { accessor: "Uint", value: t.string(), err: strconv::err_range })
                            }
                            _ => {
                                return (u64, nil)
                            }
                        }
                    }
                }
            }
        }
    }
    panic("invalid JSON token kind: " + t.kind().string())
}

function f64tou64(f64: float) -> uint64 {
    when {
        math::is_nan(f64) => {
            return 0
        }
        f64 >= MAX_UINT64 + 1 => {
            return MAX_UINT64
        }
        f64 < MIN_UINT64 => {
            return MIN_UINT64
        }
        _ => {
            return f64 as uint64
        }
    }
}

// Token.kind returns the token kind.
export function (t: Token).kind() -> Kind {
    when {
        t.raw != nil => {
            let mutable raw = t.raw
            if raw.previous_offset_start() as uint64 != t.num {
                panic(INVALID_TOKEN_PANIC)
            }
            return (t.raw.buf[raw.prev_start] as Kind).normalize()
        }
        t.num != 0 => {
            return '0'
        }
        t.str.length() != 0 => {
            return '"'
        }
        _ => {
            return INVALID_KIND
        }
    }
}

// A Kind represents the kind of a JSON token.
// A Kind is a single byte, which is conveniently the first byte of that
// kind's symbol in the grammar (except for numbers, which are always represented
// with '0').
export type Kind = byte

export const KIND_INVALID: Kind = 0

export const KIND_NULL: Kind = 'n'

export const KIND_FALSE: Kind = 'f'

export const KIND_TRUE: Kind = 't'

export const KIND_STRING: Kind = '"'

export const KIND_NUMBER: Kind = '0'

export const KIND_BEGIN_OBJECT: Kind = '{'

export const KIND_END_OBJECT: Kind = '}'

export const KIND_BEGIN_ARRAY: Kind = '['

export const KIND_END_ARRAY: Kind = ']'

const INVALID_KIND: Kind = 0

// Kind.string returns a string representation of k.
export function (k: Kind).string() -> string {
    when k is {
        0 => {
            return "invalid"
        }
        'n' => {
            return "null"
        }
        'f' => {
            return "false"
        }
        't' => {
            return "true"
        }
        '"' => {
            return "string"
        }
        '0' => {
            return "number"
        }
        '{' => {
            return "{"
        }
        '}' => {
            return "}"
        }
        '[' => {
            return "["
        }
        ']' => {
            return "]"
        }
        _ => {
            return "<invalid jsontext.Kind: " + jsonwire::quote_rune([k as byte]) + ">"
        }
    }
}

let norm_kind = ([Kind; 256]) { 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, '"', 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, '0', 0, 0, '0', '0', '0', '0', '0', '0', '0', '0', '0', '0', 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, '[', 0, ']', 0, 0, 0, 0, 0, 0, 0, 0, 'f', 0, 0, 0, 0, 0, 0, 0, 'n', 0, 0, 0, 0, 0, 't', 0, 0, 0, 0, 0, 0, '{', 0, '}', 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0 }

// Kind.normalize coalesces all possible starting characters of a number as just '0',
// and converts all invalid kinds to 0.
function (k: Kind).normalize() -> Kind {
    return norm_kind[k]
}

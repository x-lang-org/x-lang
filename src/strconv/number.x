// Copyright 2025 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// X 0.0.1 — src/strconv/number.x
module strconv

import errors
import internal.strconv
import internal.stringslite

// INT_SIZE is the size in bits of an int or uint value.
export const INT_SIZE = strconv::INT_SIZE

// parse_bool returns the boolean value represented by the string.
// It accepts 1, t, T, TRUE, true, True, 0, f, F, FALSE, false, False.
// Any other value returns an error.
export function parse_bool(str: string) -> (boolean, Error) {
    let (x, err) = strconv::parse_bool(str)
    if err != nil {
        return (x, to_error("ParseBool", str, 0, 0, err))
    }
    return (x, nil)
}

// format_bool returns "true" or "false" according to the value of b.
export function format_bool(b: boolean) -> string {
    return strconv::format_bool(b)
}

// append_bool appends "true" or "false", according to the value of b,
// to dst and returns the extended buffer.
export function append_bool(dst: [byte], b: boolean) -> [byte] {
    return strconv::append_bool(dst, b)
}

// parse_complex converts the string s to a complex number
// with the precision specified by bitSize: 64 for complex64, or 128 for complex128.
// When bitSize=64, the result still has type complex128, but it will be
// convertible to complex64 without changing its value.
// The number represented by s must be of the form N, Ni, or N±Ni, where N stands
// for a floating-point number as recognized by `parse_float`, and i is the imaginary
// component. If the second N is unsigned, a + sign is required between the two components
// as indicated by the ±. If the second N is NaN, only a + sign is accepted.
// The form may be parenthesized and cannot contain any spaces.
// The resulting complex number consists of the two components converted by ParseFloat.
// The errors that ParseComplex returns have concrete type `&NumError`
// and include err.Num = s.
// If s is not syntactically well-formed, ParseComplex returns err.Err = ErrSyntax.
// If s is syntactically well-formed but either component is more than 1/2 ULP
// away from the largest floating point number of the given component's size,
// ParseComplex returns err.Err = ErrRange and c = ±Inf for the respective component.
export function parse_complex(s: string, bit_size: integer) -> (complex64, Error) {
    let (x, err) = strconv::parse_complex(s, bit_size)
    if err != nil {
        return (x, to_error("ParseComplex", s, 0, bit_size, err))
    }
    return (x, nil)
}

// parse_float converts the string s to a floating-point number
// with the precision specified by bitSize: 32 for float32, or 64 for float64.
// When bitSize=32, the result still has type float64, but it will be
// convertible to float32 without changing its value.
// ParseFloat accepts decimal and hexadecimal floating-point numbers
// as defined by the Go syntax for [floating-point literals].
// If s is well-formed and near a valid floating-point number,
// ParseFloat returns the nearest floating-point number rounded
// using IEEE754 unbiased rounding.
// (Parsing a hexadecimal floating-point value only rounds when
// there are more bits in the hexadecimal representation than
// will fit in the mantissa.)
// The errors that ParseFloat returns have concrete type *NumError
// and include err.Num = s.
// If s is not syntactically well-formed, ParseFloat returns err.Err = ErrSyntax.
// If s is syntactically well-formed but is more than 1/2 ULP
// away from the largest floating point number of the given size,
// ParseFloat returns f = ±Inf, err.Err = ErrRange.
// ParseFloat recognizes the string "NaN", and the (possibly signed) strings "Inf" and "Infinity"
// as their respective special floating point values. It ignores case when matching.
// [floating-point literals]: https://go.dev/ref/spec#Floating-point_literals
export function parse_float(s: string, bit_size: integer) -> (float, Error) {
    let (x, err) = strconv::parse_float(s, bit_size)
    if err != nil {
        return (x, to_error("ParseFloat", s, 0, bit_size, err))
    }
    return (x, nil)
}

// parse_uint is like `parse_int` but for unsigned numbers.
// A sign prefix is not permitted.
export function parse_uint(s: string, base: integer, bit_size: integer) -> (uint64, Error) {
    let (x, err) = strconv::parse_uint(s, base, bit_size)
    if err != nil {
        return (x, to_error("ParseUint", s, base, bit_size, err))
    }
    return (x, nil)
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
// digits, err.Err = `err_syntax` and the returned value is 0;
// if the value corresponding to s cannot be represented by a
// signed integer of the given size, err.Err = `err_range` and the
// returned value is the maximum magnitude integer of the
// appropriate bitSize and sign.
// [integer literals]: https://go.dev/ref/spec#Integer_literals
export function parse_int(s: string, base: integer, bit_size: integer) -> (int64, Error) {
    let mutable err: Error = nil
    let (x, _re_0_1) = strconv::parse_int(s, base, bit_size)
    err = _re_0_1
    if err != nil {
        return (x, to_error("ParseInt", s, base, bit_size, err))
    }
    return (x, nil)
}

// atoi is equivalent to ParseInt(s, 10, 0), converted to type int.
export function atoi(s: string) -> (integer, Error) {
    let (x, err) = strconv::atoi(s)
    if err != nil {
        return (x, to_error("Atoi", s, 0, 0, err))
    }
    return (x, nil)
}

// format_complex converts the complex number c to a string of the
// form (a+bi) where a and b are the real and imaginary parts,
// formatted according to the format fmt and precision prec.
// The format fmt and precision prec have the same meaning as in `format_float`.
// It rounds the result assuming that the original was obtained from a complex
// value of bitSize bits, which must be 64 for complex64 and 128 for complex128.
export function format_complex(c: complex64, fmt: byte, prec: integer, bit_size: integer) -> string {
    return strconv::format_complex(c, fmt, prec, bit_size)
}

// format_float converts the floating-point number f to a string,
// according to the format fmt and precision prec. It rounds the
// result assuming that the original was obtained from a floating-point
// value of bitSize bits (32 for float32, 64 for float64).
// The format fmt is one of
// - 'b' (-ddddp±ddd, a binary exponent),
// - 'e' (-d.dddde±dd, a decimal exponent),
// - 'E' (-d.ddddE±dd, a decimal exponent),
// - 'f' (-ddd.dddd, no exponent),
// - 'g' ('e' for large exponents, 'f' otherwise),
// - 'G' ('E' for large exponents, 'f' otherwise),
// - 'x' (-0xd.ddddp±ddd, a hexadecimal fraction and binary exponent), or
// - 'X' (-0Xd.ddddP±ddd, a hexadecimal fraction and binary exponent).
// The precision prec controls the number of digits (excluding the exponent)
// printed by the 'e', 'E', 'f', 'g', 'G', 'x', and 'X' formats.
// For 'e', 'E', 'f', 'x', and 'X', it is the number of digits after the decimal point.
// For 'g' and 'G' it is the maximum number of significant digits (trailing
// zeros are removed).
// The special precision -1 uses the smallest number of digits
// necessary such that ParseFloat will return f exactly.
// The exponent is written as a decimal integer;
// for all formats other than 'b', it will be at least two digits.
export function format_float(f: float, fmt: byte, prec: integer, bit_size: integer) -> string {
    return strconv::format_float(f, fmt, prec, bit_size)
}

// append_float appends the string form of the floating-point number f,
// as generated by `format_float`, to dst and returns the extended buffer.
export function append_float(dst: [byte], f: float, fmt: byte, prec: integer, bit_size: integer) -> [byte] {
    return strconv::append_float(dst, f, fmt, prec, bit_size)
}

// format_uint returns the string representation of i in the given base,
// for 2 <= base <= 36. The result uses the lower-case letters 'a' to 'z'
// for digit values >= 10.
export function format_uint(i: uint64, base: integer) -> string {
    return strconv::format_uint(i, base)
}

// format_int returns the string representation of i in the given base,
// for 2 <= base <= 36. The result uses the lower-case letters 'a' to 'z'
// for digit values >= 10.
export function format_int(i: int64, base: integer) -> string {
    return strconv::format_int(i, base)
}

// itoa is equivalent to [FormatInt](int64(i), 10).
export function itoa(i: integer) -> string {
    return strconv::itoa(i)
}

// append_int appends the string form of the integer i,
// as generated by `format_int`, to dst and returns the extended buffer.
export function append_int(dst: [byte], i: int64, base: integer) -> [byte] {
    return strconv::append_int(dst, i, base)
}

// append_uint appends the string form of the unsigned integer i,
// as generated by `format_uint`, to dst and returns the extended buffer.
export function append_uint(dst: [byte], i: uint64, base: integer) -> [byte] {
    return strconv::append_uint(dst, i, base)
}

// to_error converts from internal/strconv.Error to the error guaranteed by this package's APIs.
function to_error(fn: string, s: string, base: integer, bit_size: integer, err: Error) -> Error {
    when err is {
        strconv::ERR_SYNTAX => {
            return syntax_error(fn, s)
        }
        strconv::ERR_RANGE => {
            return range_error(fn, s)
        }
        strconv::ERR_BASE => {
            return base_error_inner(fn, s, base)
        }
        strconv::ERR_BIT_SIZE => {
            return bit_size_error_inner(fn, s, bit_size)
        }
    }
    return err
}

// err_range indicates that a value is out of range for the target type.
export let err_range = errors::new("value out of range")

// err_syntax indicates that a value does not have the right syntax for the target type.
export let err_syntax = errors::new("invalid syntax")

// A NumError records a failed conversion.
export struct NumError {
    export func: string,
    export num: string,
    export err: Error,
}

export function (e: &NumError).error() -> string {
    return "strconv." + e.func + ": " + "parsing " + quote(e.num) + ": " + e.err.error()
}

export function (e: &NumError).unwrap() -> Error {
    return e.err
}

function syntax_error(fn: string, str: string) -> &NumError {
    return &NumError { func: fn, num: stringslite::clone(str), err: err_syntax }
}

function range_error(fn: string, str: string) -> &NumError {
    return &NumError { func: fn, num: stringslite::clone(str), err: err_range }
}

function base_error_inner(fn: string, str: string, base: integer) -> &NumError {
    return &NumError { func: fn, num: stringslite::clone(str), err: errors::new("invalid base " + itoa(base)) }
}

function bit_size_error_inner(fn: string, str: string, bit_size: integer) -> &NumError {
    return &NumError { func: fn, num: stringslite::clone(str), err: errors::new("invalid bit size " + itoa(bit_size)) }
}

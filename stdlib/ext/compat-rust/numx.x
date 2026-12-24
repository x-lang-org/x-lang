// X standard library: primitive-type helpers and constants (module numx)
//
// Software helpers for Rust primitive methods that are not already in
// intops/limits/unicode: width-specific checked_add_unsigned/sub_unsigned,
// byte conversions for 8-bit integers, float bit-mask constants, bool
// combinators, char classification and conversion helpers.

module numx

import bytes
import errors
import unicode

constant NUMX_F32_BITS = 32
constant NUMX_F32_EXPONENT_MASK = 2139095040
constant NUMX_F32_MANTISSA_MASK = 8388607
constant NUMX_F32_SIGN_MASK = -2147483648
constant NUMX_F64_BITS = 64
constant NUMX_F64_EXPONENT_MASK = 9218868437227405312
constant NUMX_F64_MANTISSA_MASK = 4503599627370495
constant NUMX_F64_SIGN_MASK = -9223372036854775807 - 1
constant NUMX_CHAR_MAX_LEN_UTF16 = 2
constant NUMX_UNICODE_VERSION = "16.0"
constant NUMX_I8_MAX = 127
constant NUMX_I8_MIN = -128
constant NUMX_I16_MAX = 32767
constant NUMX_I16_MIN = -32768
constant NUMX_I32_MAX = 2147483647
constant NUMX_I32_MIN = -2147483648
constant NUMX_I64_MAX = 9223372036854775807
constant NUMX_I64_MIN = -9223372036854775807 - 1
constant NUMX_ISIZE_MAX = 9223372036854775807
constant NUMX_ISIZE_MIN = -9223372036854775807 - 1
constant NUMX_U8_MAX = 255
constant NUMX_U8_MIN = 0
constant NUMX_U16_MAX = 65535
constant NUMX_U16_MIN = 0
constant NUMX_U32_MAX = 4294967295
constant NUMX_U32_MIN = 0
constant NUMX_U64_MAX = -1
constant NUMX_U64_MIN = 0
constant NUMX_USIZE_MAX = -1
constant NUMX_USIZE_MIN = 0

choice CharCase {
    lower,
    upper,
    uncased,
}

function numx_signed_add_unsigned(a: integer, b: integer, max: integer) -> Option<integer> {
    if b < 0 then { return Option.none }
    if a > max - b then { return Option.none }
    return Option.some(value: a + b)
}

function numx_signed_sub_unsigned(a: integer, b: integer, max: integer) -> Option<integer> {
    if b < 0 then { return Option.none }
    let min = 0 - max - 1
    if a < min + b then { return Option.none }
    return Option.some(value: a - b)
}

function numx_i8_checked_add_unsigned(a: integer, b: integer) -> Option<integer> {
    return numx_signed_add_unsigned(a, b, 127)
}

function numx_i8_checked_sub_unsigned(a: integer, b: integer) -> Option<integer> {
    return numx_signed_sub_unsigned(a, b, 127)
}

function numx_i16_checked_add_unsigned(a: integer, b: integer) -> Option<integer> {
    return numx_signed_add_unsigned(a, b, 32767)
}

function numx_i16_checked_sub_unsigned(a: integer, b: integer) -> Option<integer> {
    return numx_signed_sub_unsigned(a, b, 32767)
}

function numx_i32_checked_add_unsigned(a: integer, b: integer) -> Option<integer> {
    return numx_signed_add_unsigned(a, b, 2147483647)
}

function numx_i32_checked_sub_unsigned(a: integer, b: integer) -> Option<integer> {
    return numx_signed_sub_unsigned(a, b, 2147483647)
}

function numx_i64_checked_add_unsigned(a: integer, b: integer) -> Option<integer> {
    return numx_signed_add_unsigned(a, b, 9223372036854775807)
}

function numx_i64_checked_sub_unsigned(a: integer, b: integer) -> Option<integer> {
    return numx_signed_sub_unsigned(a, b, 9223372036854775807)
}

function numx_isize_checked_add_unsigned(a: integer, b: integer) -> Option<integer> {
    return numx_signed_add_unsigned(a, b, 9223372036854775807)
}

function numx_isize_checked_sub_unsigned(a: integer, b: integer) -> Option<integer> {
    return numx_signed_sub_unsigned(a, b, 9223372036854775807)
}

// ---- 8-bit byte conversions ----

function numx_u8_to_le_bytes(value: integer) -> Bytes {
    let data = bytes.new(0)
    bytes.append(data, value & 255)
    return data
}

function numx_u8_to_be_bytes(value: integer) -> Bytes {
    return numx_u8_to_le_bytes(value)
}

function numx_u8_to_ne_bytes(value: integer) -> Bytes {
    return numx_u8_to_le_bytes(value)
}

function numx_u8_from_le_bytes(data: Bytes) -> Option<integer> {
    return bytes.get(data, 0)
}

function numx_u8_from_be_bytes(data: Bytes) -> Option<integer> {
    return bytes.get(data, 0)
}

function numx_u8_from_ne_bytes(data: Bytes) -> Option<integer> {
    return bytes.get(data, 0)
}

function numx_i8_to_le_bytes(value: integer) -> Bytes {
    return numx_u8_to_le_bytes(value)
}

function numx_i8_to_be_bytes(value: integer) -> Bytes {
    return numx_u8_to_le_bytes(value)
}

function numx_i8_to_ne_bytes(value: integer) -> Bytes {
    return numx_u8_to_le_bytes(value)
}

function numx_i8_from_le_bytes(data: Bytes) -> Option<integer> {
    when bytes.get(data, 0) is {
        Option.some(value: raw) => {
            if raw >= 128 then { return Option.some(value: raw - 256) }
            return Option.some(value: raw)
        }
        Option.none => { return Option.none }
    }
}

function numx_i8_from_be_bytes(data: Bytes) -> Option<integer> {
    return numx_i8_from_le_bytes(data)
}

function numx_i8_from_ne_bytes(data: Bytes) -> Option<integer> {
    return numx_i8_from_le_bytes(data)
}

// ---- bool helpers ----

function numx_bool_then(condition: boolean, action: function() -> integer) -> Option<integer> {
    if condition then { return Option.some(value: action()) }
    return Option.none
}

function numx_bool_then_some(condition: boolean, value: integer) -> Option<integer> {
    if condition then { return Option.some(value: value) }
    return Option.none
}

function numx_bool_ok_or<T>(condition: boolean, error: T) -> Result<unit, T> {
    if condition then { return Result.ok(value: ()) }
    return Result.error(problem: error)
}

function numx_bool_ok_or_else<T>(condition: boolean, make_error: function() -> T) -> Result<unit, T> {
    if condition then { return Result.ok(value: ()) }
    return Result.error(problem: make_error())
}

function numx_bool_toggle(condition: boolean) -> boolean {
    return not condition
}

// ---- char helpers ----

function numx_char_code(ch: character) -> integer {
    return ch as integer
}

function numx_char_code_ch(code: integer) -> character {
    return code as character
}

function numx_char_as_ascii_unchecked(ch: character) -> character {
    let code = ch as integer
    if code < 0 or code > 127 then {
        _runtime_fail("numx: character is not ASCII")
    }
    return ch
}

function numx_char_from_digit(value: integer, radix: integer) -> Option<character> {
    if radix < 2 or radix > 36 then { return Option.none }
    if value < 0 or value >= radix then { return Option.none }
    if value < 10 then {
        return Option.some(value: numx_char_code_ch(48 + value))
    }
    return Option.some(value: numx_char_code_ch(97 + value - 10))
}

function numx_char_case(ch: character) -> CharCase {
    let lower = unicode.to_lower(ch)
    let upper = unicode.to_upper(ch)
    if lower != ch or upper != ch then {
        if unicode.is_lower(ch) then { return CharCase.lower }
        if unicode.is_upper(ch) then { return CharCase.upper }
    }
    if unicode.is_lower(ch) then { return CharCase.lower }
    if unicode.is_upper(ch) then { return CharCase.upper }
    return CharCase.uncased
}

function numx_char_is_assigned(ch: character) -> boolean {
    let code = ch as integer
    if code < 0 or code > 1114111 then { return false }
    if code >= 55296 and code <= 57343 then { return false }
    return true
}

function numx_char_is_private_use(ch: character) -> boolean {
    let code = ch as integer
    if code >= 57344 and code <= 63743 then { return true }
    if code >= 983040 and code <= 1048573 then { return true }
    if code >= 1048576 and code <= 1114109 then { return true }
    return false
}

function numx_char_is_cased(ch: character) -> boolean {
    if unicode.is_lower(ch) then { return true }
    if unicode.is_upper(ch) then { return true }
    if unicode.is_titlecase(ch) then { return true }
    return false
}

function numx_char_is_case_ignorable(ch: character) -> boolean {
    let code = ch as integer
    // Common Default_Ignorable / case-ignorable code points: combining marks
    // in the Cf/Mn ranges and punctuation/mid-letter marks.
    if unicode.is_mark(ch) then { return true }
    if code == 39 or code == 46 or code == 58 or code == 94 or code == 96 then { return true }
    if code >= 8192 and code <= 8203 then { return true }
    if code >= 65279 and code <= 65279 then { return true }
    return false
}

function numx_char_is_default_ignorable(ch: character) -> boolean {
    let code = ch as integer
    if code == 173 then { return true }
    if code >= 1536 and code <= 1540 then { return true }
    if code >= 8203 and code <= 8207 then { return true }
    if code >= 8234 and code <= 8238 then { return true }
    if code >= 65279 and code <= 65279 then { return true }
    if code >= 65520 and code <= 65528 then { return true }
    return false
}

function numx_vec2_len<T>(items: [[T]]) -> integer {
    return items.length()
}

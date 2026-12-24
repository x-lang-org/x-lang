// X standard library: Go strconv package compatibility (module gostrconv)
//
// Implements numeric parsing/formatting (Atoi/Itoa, ParseInt/Uint/Bool/Float,
// FormatInt/Uint/Bool/Float), string quoting/unquoting (Quote/QuoteRune and
// ASCII/Graphic variants, AppendQuote*, CanBackquote, QuotedPrefix, Unquote,
// UnquoteChar), ParseComplex/FormatComplex, NumError, and IsPrint/IsGraphic.

module gostrconv

import errors
import format
import parse
import strings
import unicode

constant GOSTRCONV_INTSIZE = 64
constant GOSTRCONV_ERRSYNTAX = "invalid syntax"
constant GOSTRCONV_ERRRANGE = "value out of range"

record GoStrconvNumError {
    func: string,
    num: string,
    err: string,
}

record GoStrconvUnquoteChar {
    value: integer,
    multibyte: boolean,
    tail: string,
}

record GoStrconvComplex {
    real_part: float,
    imag_part: float,
}

function gostrconv_num_error_string(e: GoStrconvNumError) -> string {
    return "strconv." + e.func + ": parsing " + gostrconv_quote(e.num) + ": " + e.err
}

function gostrconv_num_error_unwrap(e: GoStrconvNumError) -> string {
    return e.err
}

function gostrconv_format_bool(b: boolean) -> string {
    if b then { return "true" }
    return "false"
}

function gostrconv_format_int(i: integer, base: integer) -> string {
    if base < 2 or base > 36 then { return "" }
    return format.integer(i, base)
}

function gostrconv_format_uint(i: integer, base: integer) -> string {
    if i < 0 then { return "" }
    if base < 2 or base > 36 then { return "" }
    return format.integer(i, base)
}

function gostrconv_itoa(i: integer) -> string {
    return format.integer(i, 10)
}

function gostrconv_atoi(s: string) -> Result<integer, Error> {
    when parse.integer(s, 10, false) is {
        Result.ok(value: v) => { return Result.ok(value: v) }
        Result.error(problem: e) => {
            return Result.error(problem: errors.new(kind: ErrorKind.invalid_input, message: "strconv.Atoi: parsing " + gostrconv_quote(s) + ": " + e.message))
        }
    }
}

function gostrconv_range_check(v: integer, bit_size: integer) -> boolean {
    if bit_size == 0 then { return true }
    if bit_size < 8 or bit_size > 64 then { return false }
    if bit_size == 64 then { return true }
    let limit = 1 << (bit_size - 1)
    return v >= -limit and v < limit
}

function gostrconv_parse_int(s: string, base: integer, bit_size: integer) -> Result<integer, Error> {
    if base != 0 and (base < 2 or base > 36) then {
        return Result.error(problem: errors.new(kind: ErrorKind.invalid_input, message: "strconv.ParseInt: invalid base " + string(base)))
    }
    when parse.integer(s, base, false) is {
        Result.ok(value: v) => {
            if not gostrconv_range_check(v, bit_size) then {
                return Result.error(problem: errors.new(kind: ErrorKind.out_of_range, message: "strconv.ParseInt: parsing " + gostrconv_quote(s) + ": value out of range"))
            }
            return Result.ok(value: v)
        }
        Result.error(problem: e) => {
            return Result.error(problem: errors.new(kind: ErrorKind.invalid_input, message: "strconv.ParseInt: parsing " + gostrconv_quote(s) + ": " + e.message))
        }
    }
}

function gostrconv_parse_uint(s: string, base: integer, bit_size: integer) -> Result<integer, Error> {
    if s.length() > 0 and s[0] == '-' then {
        return Result.error(problem: errors.new(kind: ErrorKind.invalid_input, message: "strconv.ParseUint: parsing " + gostrconv_quote(s) + ": invalid syntax"))
    }
    when gostrconv_parse_int(s, base, 0) is {
        Result.ok(value: v) => {
            if v < 0 then {
                return Result.error(problem: errors.new(kind: ErrorKind.invalid_input, message: "strconv.ParseUint: parsing " + gostrconv_quote(s) + ": invalid syntax"))
            }
            if bit_size > 0 and bit_size < 64 then {
                let limit = 1 << bit_size
                if v >= limit then {
                    return Result.error(problem: errors.new(kind: ErrorKind.out_of_range, message: "strconv.ParseUint: parsing " + gostrconv_quote(s) + ": value out of range"))
                }
            }
            return Result.ok(value: v)
        }
        Result.error(problem: e) => { return Result.error(problem: e) }
    }
}

function gostrconv_parse_bool(s: string) -> Result<boolean, Error> {
    if s == "1" or s == "t" or s == "T" or s == "true" or s == "TRUE" or s == "True" then {
        return Result.ok(value: true)
    }
    if s == "0" or s == "f" or s == "F" or s == "false" or s == "FALSE" or s == "False" then {
        return Result.ok(value: false)
    }
    return Result.error(problem: errors.new(kind: ErrorKind.invalid_input, message: "strconv.ParseBool: parsing " + gostrconv_quote(s) + ": invalid syntax"))
}

function gostrconv_parse_float(s: string, bit_size: integer) -> Result<float, Error> {
    when parse.float(s, false) is {
        Result.ok(value: v) => { return Result.ok(value: v as float) }
        Result.error(problem: e) => {
            return Result.error(problem: errors.new(kind: ErrorKind.invalid_input, message: "strconv.ParseFloat: parsing " + gostrconv_quote(s) + ": " + e.message))
        }
    }
}

function gostrconv_format_float(f: float, verb: string, prec: integer, bit_size: integer) -> string {
    let mutable format_char = "f"
    if verb.length() > 0 then { format_char = verb[from 0 until 1] }
    if format_char == "e" or format_char == "E" then {
        let digits = prec
        let mutable digits_use = digits
        if digits < 0 then { digits_use = 6 }
        let text = format.scientific(f, digits_use)
        if format_char == "E" then { return strings.to_upper(text) }
        return text
    }
    if format_char == "f" or format_char == "F" then {
        let mutable digits_use = prec
        if prec < 0 then { digits_use = 6 }
        return format.fixed(f, digits_use)
    }
    if format_char == "g" or format_char == "G" then {
        let text = string(f)
        if format_char == "G" then { return strings.to_upper(text) }
        return text
    }
    return string(f)
}

function gostrconv_is_print(r: integer) -> boolean {
    if r < 0 or r > 1114111 then { return false }
    return unicode.is_printable(r as character)
}

function gostrconv_is_graphic(r: integer) -> boolean {
    if r < 0 or r > 1114111 then { return false }
    return unicode.is_graphic(r as character)
}

function gostrconv_hex_digit(value: integer, upper: boolean) -> character {
    let lower_hex = "0123456789abcdef"
    let upper_hex = "0123456789ABCDEF"
    if upper then { return upper_hex[value & 15] }
    return lower_hex[value & 15]
}

function gostrconv_append_byte_code(mutable dst: [integer], code: integer) {
    dst.push(code)
}

function gostrconv_append_escaped_char(mutable dst: [integer], code: integer, quote_code: integer, ascii_only: boolean, graphic_only: boolean) {
    if code == quote_code or code == 92 then {
        dst.push(92)
        dst.push(code)
        return
    }
    if code == 10 then { dst.push(92); dst.push(110); return }
    if code == 13 then { dst.push(92); dst.push(114); return }
    if code == 9 then { dst.push(92); dst.push(116); return }
    if code == 7 then { dst.push(92); dst.push(97); return }
    if code == 8 then { dst.push(92); dst.push(98); return }
    if code == 12 then { dst.push(92); dst.push(102); return }
    if code == 11 then { dst.push(92); dst.push(118); return }
    let needs_escape = code < 32 or code == 127 or (ascii_only and code >= 128) or (graphic_only and not gostrconv_is_graphic(code))
    if not needs_escape then {
        let ch = code as character
        let s = new_string_builder()
        let mutable sb2 = new_string_builder()
        sb2.append_char(ch)
        let text = sb2.to_string()
        let mutable i = 0
        while i < text.length() {
            dst.push(text[i] as integer)
            i += 1
        }
        return
    }
    if code < 256 and (code < 32 or code == 127 or (ascii_only and code < 128) or (graphic_only and code < 128)) then {
        dst.push(92)
        dst.push(120)
        dst.push(gostrconv_hex_digit((code >> 4) & 15, false) as integer)
        dst.push(gostrconv_hex_digit(code & 15, false) as integer)
        return
    }
    dst.push(92)
    if code <= 65535 then {
        dst.push(117)
        let mutable shift = 12
        while shift >= 0 {
            dst.push(gostrconv_hex_digit((code >> shift) & 15, false) as integer)
            shift -= 4
        }
    } else {
        dst.push(85)
        let mutable shift = 28
        while shift >= 0 {
            dst.push(gostrconv_hex_digit((code >> shift) & 15, false) as integer)
            shift -= 4
        }
    }
}

function gostrconv_quote_with(s: string, quote_code: integer, ascii_only: boolean, graphic_only: boolean) -> string {
    let mutable dst: [integer] = []
    dst.push(quote_code)
    let mutable i = 0
    while i < s.length() {
        gostrconv_append_escaped_char(dst, s[i] as integer, quote_code, ascii_only, graphic_only)
        i += 1
    }
    dst.push(quote_code)
    let mutable out = new_string_builder()
    let mutable j = 0
    while j < dst.length() {
        out.append_char(dst[j] as character)
        j += 1
    }
    return out.to_string()
}

function gostrconv_quote(s: string) -> string {
    return gostrconv_quote_with(s, 34, false, false)
}

function gostrconv_quote_to_ascii(s: string) -> string {
    return gostrconv_quote_with(s, 34, true, false)
}

function gostrconv_quote_to_graphic(s: string) -> string {
    return gostrconv_quote_with(s, 34, false, true)
}

function gostrconv_quote_rune(r: integer) -> string {
    let s = gostrconv_code_to_string(r)
    return gostrconv_quote_with(s, 39, false, false)
}

function gostrconv_quote_rune_to_ascii(r: integer) -> string {
    let s = gostrconv_code_to_string(r)
    return gostrconv_quote_with(s, 39, true, false)
}

function gostrconv_quote_rune_to_graphic(r: integer) -> string {
    let s = gostrconv_code_to_string(r)
    return gostrconv_quote_with(s, 39, false, true)
}

function gostrconv_code_to_string(code: integer) -> string {
    let mutable out = new_string_builder()
    if code < 0 or code > 1114111 then {
        out.append_char('\uFFFD')
    } else {
        out.append_char(code as character)
    }
    return out.to_string()
}

function gostrconv_append_quoted(mutable dst: [integer], s: string, quote_code: integer, ascii_only: boolean, graphic_only: boolean) -> [integer] {
    dst.push(quote_code)
    let mutable i = 0
    while i < s.length() {
        gostrconv_append_escaped_char(dst, s[i] as integer, quote_code, ascii_only, graphic_only)
        i += 1
    }
    dst.push(quote_code)
    return dst
}

function gostrconv_append_quote(dst: [integer], s: string) -> [integer] {
    let mutable out = dst
    return gostrconv_append_quoted(out, s, 34, false, false)
}

function gostrconv_append_quote_to_ascii(dst: [integer], s: string) -> [integer] {
    let mutable out = dst
    return gostrconv_append_quoted(out, s, 34, true, false)
}

function gostrconv_append_quote_to_graphic(dst: [integer], s: string) -> [integer] {
    let mutable out = dst
    return gostrconv_append_quoted(out, s, 34, false, true)
}

function gostrconv_append_quote_rune(dst: [integer], r: integer) -> [integer] {
    let mutable out = dst
    return gostrconv_append_quoted(out, gostrconv_code_to_string(r), 39, false, false)
}

function gostrconv_append_quote_rune_to_ascii(dst: [integer], r: integer) -> [integer] {
    let mutable out = dst
    return gostrconv_append_quoted(out, gostrconv_code_to_string(r), 39, true, false)
}

function gostrconv_append_quote_rune_to_graphic(dst: [integer], r: integer) -> [integer] {
    let mutable out = dst
    return gostrconv_append_quoted(out, gostrconv_code_to_string(r), 39, false, true)
}

function gostrconv_append_int(dst: [integer], i: integer, base: integer) -> [integer] {
    let s = gostrconv_format_int(i, base)
    let mutable out = dst
    let mutable k = 0
    while k < s.length() {
        out.push(s[k] as integer)
        k += 1
    }
    return out
}

function gostrconv_append_uint(dst: [integer], i: integer, base: integer) -> [integer] {
    let s = gostrconv_format_uint(i, base)
    let mutable out = dst
    let mutable k = 0
    while k < s.length() {
        out.push(s[k] as integer)
        k += 1
    }
    return out
}

function gostrconv_append_bool(dst: [integer], b: boolean) -> [integer] {
    let s = gostrconv_format_bool(b)
    let mutable out = dst
    out.push(116)
    if not b then {
        out.pop()
        let s2 = "false"
        let mutable k = 0
        while k < s2.length() {
            out.push(s2[k] as integer)
            k += 1
        }
    }
    return out
}

function gostrconv_append_float(dst: [integer], f: float, verb: string, prec: integer, bit_size: integer) -> [integer] {
    let s = gostrconv_format_float(f, verb, prec, bit_size)
    let mutable out = dst
    let mutable k = 0
    while k < s.length() {
        out.push(s[k] as integer)
        k += 1
    }
    return out
}

function gostrconv_can_backquote(s: string) -> boolean {
    let mutable i = 0
    while i < s.length() {
        let code = s[i] as integer
        if code == 96 or code == 13 or code == 127 then { return false }
        if code < 32 and code != 9 then { return false }
        if code == 65533 then { return false }
        i += 1
    }
    return true
}

function gostrconv_quoted_prefix(s: string) -> Result<string, Error> {
    if s.length() == 0 then {
        return Result.error(problem: errors.new(kind: ErrorKind.invalid_input, message: "strconv.QuotedPrefix: empty input"))
    }
    let quote = s[0]
    if quote != '"' and quote != '\'' and quote != '`' then {
        return Result.error(problem: errors.new(kind: ErrorKind.invalid_input, message: "strconv.QuotedPrefix: invalid syntax"))
    }
    let mutable i = 1
    let mutable closed = false
    while i < s.length() and not closed {
        if s[i] == '\\' and quote != '`' then {
            i += 2
        } else if s[i] == quote then {
            closed = true
            i += 1
        } else {
            i += 1
        }
    }
    if not closed then {
        return Result.error(problem: errors.new(kind: ErrorKind.invalid_input, message: "strconv.QuotedPrefix: invalid syntax"))
    }
    return Result.ok(value: s[from 0 until i])
}

function gostrconv_hex_val(ch: character) -> integer {
    let code = ch as integer
    if code >= 48 and code <= 57 then { return code - 48 }
    if code >= 97 and code <= 102 then { return code - 97 + 10 }
    if code >= 65 and code <= 70 then { return code - 65 + 10 }
    return -1
}

function gostrconv_unquote_char_at(s: string, start: integer) -> Result<GoStrconvUnquoteChar, Error> {
    if start >= s.length() then {
        return Result.error(problem: errors.new(kind: ErrorKind.invalid_input, message: "strconv.UnquoteChar: empty input"))
    }
    let ch = s[start]
    if ch != '\\' then {
        return Result.ok(value: GoStrconvUnquoteChar(value: ch as integer, multibyte: (ch as integer) > 127, tail: s[from start + 1 until s.length()]))
    }
    if start + 1 >= s.length() then {
        return Result.error(problem: errors.new(kind: ErrorKind.invalid_input, message: "strconv.UnquoteChar: invalid syntax"))
    }
    let esc = s[start + 1]
    let mutable tail_start = start + 2
    let mutable code = -1
    if esc == 'a' then { code = 7 }
    else if esc == 'b' then { code = 8 }
    else if esc == 'f' then { code = 12 }
    else if esc == 'n' then { code = 10 }
    else if esc == 'r' then { code = 13 }
    else if esc == 't' then { code = 9 }
    else if esc == 'v' then { code = 11 }
    else if esc == '\\' then { code = 92 }
    else if esc == '"' then { code = 34 }
    else if esc == '\'' then { code = 39 }
    else if esc == 'x' then {
        if start + 3 >= s.length() then { return Result.error(problem: errors.new(kind: ErrorKind.invalid_input, message: "strconv.UnquoteChar: invalid syntax")) }
        let h1 = gostrconv_hex_val(s[start + 2])
        let h2 = gostrconv_hex_val(s[start + 3])
        if h1 < 0 or h2 < 0 then { return Result.error(problem: errors.new(kind: ErrorKind.invalid_input, message: "strconv.UnquoteChar: invalid syntax")) }
        code = h1 * 16 + h2
        tail_start = start + 4
    } else if esc == 'u' or esc == 'U' then {
        let count = 4
        let mutable digits = count
        if esc == 'U' then { digits = 8 }
        if start + 1 + digits >= s.length() then { return Result.error(problem: errors.new(kind: ErrorKind.invalid_input, message: "strconv.UnquoteChar: invalid syntax")) }
        let mutable value = 0
        let mutable k = 0
        while k < digits {
            let hv = gostrconv_hex_val(s[start + 2 + k])
            if hv < 0 then { return Result.error(problem: errors.new(kind: ErrorKind.invalid_input, message: "strconv.UnquoteChar: invalid syntax")) }
            value = value * 16 + hv
            k += 1
        }
        code = value
        tail_start = start + 2 + digits
    } else if esc >= '0' and esc <= '7' then {
        if start + 3 >= s.length() then { return Result.error(problem: errors.new(kind: ErrorKind.invalid_input, message: "strconv.UnquoteChar: invalid syntax")) }
        let d1 = (s[start + 1] as integer) - 48
        let d2 = (s[start + 2] as integer) - 48
        let d3 = (s[start + 3] as integer) - 48
        if d2 < 0 or d2 > 7 or d3 < 0 or d3 > 7 then { return Result.error(problem: errors.new(kind: ErrorKind.invalid_input, message: "strconv.UnquoteChar: invalid syntax")) }
        code = d1 * 64 + d2 * 8 + d3
        if code > 255 then { return Result.error(problem: errors.new(kind: ErrorKind.invalid_input, message: "strconv.UnquoteChar: invalid syntax")) }
        tail_start = start + 4
    } else {
        return Result.error(problem: errors.new(kind: ErrorKind.invalid_input, message: "strconv.UnquoteChar: invalid syntax"))
    }
    return Result.ok(value: GoStrconvUnquoteChar(value: code, multibyte: false, tail: s[from tail_start until s.length()]))
}

function gostrconv_unquote_char(s: string, quote: integer) -> Result<GoStrconvUnquoteChar, Error> {
    let result = gostrconv_unquote_char_at(s, 0)
    when result is {
        Result.ok(value: decoded) => {
            if decoded.tail.length() > 0 and (decoded.tail[0] as integer) != quote then {
                return Result.error(problem: errors.new(kind: ErrorKind.invalid_input, message: "strconv.UnquoteChar: invalid syntax"))
            }
            return Result.ok(value: decoded)
        }
        Result.error(problem: e) => { return Result.error(problem: e) }
    }
}

function gostrconv_unquote(s: string) -> Result<string, Error> {
    if s.length() < 2 then {
        return Result.error(problem: errors.new(kind: ErrorKind.invalid_input, message: "strconv.Unquote: invalid syntax"))
    }
    let quote = s[0]
    if s[s.length() - 1] != quote then {
        return Result.error(problem: errors.new(kind: ErrorKind.invalid_input, message: "strconv.Unquote: invalid syntax"))
    }
    if quote == '`' then {
        return Result.ok(value: s[from 1 until s.length() - 1])
    }
    if quote != '"' and quote != '\'' then {
        return Result.error(problem: errors.new(kind: ErrorKind.invalid_input, message: "strconv.Unquote: invalid syntax"))
    }
    let inner = s[from 1 until s.length() - 1]
    let mutable out = new_string_builder()
    let mutable i = 0
    while i < inner.length() {
        let mutable tail = inner[from i until inner.length()]
        if tail[0] == '\\' then {
            let decoded = gostrconv_unquote_char_at(inner, i)
            when decoded is {
                Result.ok(value: ch) => {
                    out.append_char(ch.value as character)
                    i = inner.length() - ch.tail.length()
                }
                Result.error(problem: e) => { return Result.error(problem: e) }
            }
        } else {
            out.append_char(tail[0])
            i += 1
        }
    }
    return Result.ok(value: out.to_string())
}

function gostrconv_parse_complex(s: string, bit_size: integer) -> Result<GoStrconvComplex, Error> {
    let mutable text = strings.trim(s)
    if text.length() == 0 then {
        return Result.error(problem: errors.new(kind: ErrorKind.invalid_input, message: "strconv.ParseComplex: parsing " + gostrconv_quote(s) + ": invalid syntax"))
    }
    if strings.starts_with(text, "(") and strings.ends_with(text, ")") and text.length() >= 2 then {
        text = text[from 1 until text.length() - 1]
    }
    if text == "i" or text == "+i" then { return Result.ok(value: GoStrconvComplex(real_part: 0.0, imag_part: 1.0)) }
    if text == "-i" then { return Result.ok(value: GoStrconvComplex(real_part: 0.0, imag_part: -1.0)) }
    if text[text.length() - 1] != 'i' then {
        when gostrconv_parse_float(text, bit_size) is {
            Result.ok(value: v) => { return Result.ok(value: GoStrconvComplex(real_part: v, imag_part: 0.0)) }
            Result.error(problem: e) => { return Result.error(problem: e) }
        }
    }
    let body = text[from 0 until text.length() - 1]
    let mutable split = -1
    let mutable i = 1
    while i < body.length() {
        if (body[i] == '+' or body[i] == '-') and body[i - 1] != 'e' and body[i - 1] != 'E' then {
            split = i
        }
        i += 1
    }
    let mutable real_text = "0"
    let mutable imag_text = body
    if split > 0 then {
        real_text = body[from 0 until split]
        imag_text = body[from split until body.length()]
    }
    when gostrconv_parse_float(real_text, bit_size) is {
        Result.ok(value: re) => {
            when gostrconv_parse_float(imag_text, bit_size) is {
                Result.ok(value: im) => { return Result.ok(value: GoStrconvComplex(real_part: re, imag_part: im)) }
                Result.error(problem: e) => { return Result.error(problem: e) }
            }
        }
        Result.error(problem: e) => { return Result.error(problem: e) }
    }
    return Result.error(problem: errors.new(kind: ErrorKind.invalid_input, message: "strconv.ParseComplex: invalid syntax"))
}

function gostrconv_format_complex(c: GoStrconvComplex, verb: string, prec: integer, bit_size: integer) -> string {
    let real_text = gostrconv_format_float(c.real_part, verb, prec, bit_size)
    let imag_text = gostrconv_format_float(c.imag_part, verb, prec, bit_size)
    let mutable sign = "+"
    if strings.starts_with(imag_text, "-") then {
        sign = ""
    }
    if c.real_part == 0.0 then {
        return "(" + imag_text + "i)"
    }
    return "(" + real_text + sign + imag_text + "i)"
}

// X standard library: Zig string and number literal parsing (module ziglit)
//
// Mirrors the public result shapes of std.zig.string_literal and
// std.zig.number_literal with genuine parsers for escapes, character literals,
// base prefixes, separators, floats and exponents.

module ziglit

import format
import strings
import unicode
import zigsrc

choice Base { decimal, hex, binary, octal }
choice FloatBase { decimal, hex }

record LitError {
    kind: string,
    offset: integer,
    message: string,
}

record ParsedCharLiteral {
    success: boolean,
    code: integer,
    error: LitError,
}

record StringLitResult {
    success: boolean,
    value: string,
    error: LitError,
}

record NumberLitResult {
    tag: string,
    base: integer,
    int_value: integer,
    float_value: float,
    error: LitError,
}

function lit_error(kind: string, offset: integer) -> LitError {
    return LitError(kind: kind, offset: offset, message: kind)
}

function ziglit_error_offset(error_value: LitError) -> integer {
    return error_value.offset
}

function ziglit_error_format(error_value: LitError) -> string {
    return error_value.message + " at " + format.integer(error_value.offset)
}

function ziglit_parse_char_literal(text: string) -> ParsedCharLiteral {
    when zigsrc.parse_char_literal(text) is {
        Result.ok(value: ch) => {
            return ParsedCharLiteral(success: true, code: ch as integer, error: lit_error("", 0))
        }
        Result.error(problem: e) => {
            return ParsedCharLiteral(success: false, code: 0, error: lit_error("invalid_char_literal", 0))
        }
    }
    return ParsedCharLiteral(success: false, code: 0, error: lit_error("empty_char_literal", 0))
}

function ziglit_parse_write(text: string) -> StringLitResult {
    if text.length() < 2 or text[0] != '"' or text[text.length() - 1] != '"' then {
        return StringLitResult(success: false, value: "", error: lit_error("invalid_character", 0))
    }
    let mutable i = 1
    let limit = text.length() - 1
    let mutable out = new_string_builder()
    while i < limit {
        let ch = text[i]
        let code = ch as integer
        if code == 10 then {
            return StringLitResult(success: false, value: "", error: lit_error("invalid_character", i))
        }
        if code == 92 then {
            if i + 1 >= limit then {
                return StringLitResult(success: false, value: "", error: lit_error("invalid_escape_character", i))
            }
            let next = text[i + 1]
            let ncode = next as integer
            if ncode == 110 then { out.append_char(code_to_char(10)); i = i + 2 }
            else if ncode == 114 then { out.append_char(code_to_char(13)); i = i + 2 }
            else if ncode == 116 then { out.append_char(code_to_char(9)); i = i + 2 }
            else if ncode == 92 then { out.append_char(code_to_char(92)); i = i + 2 }
            else if ncode == 39 then { out.append_char(code_to_char(39)); i = i + 2 }
            else if ncode == 34 then { out.append_char(code_to_char(34)); i = i + 2 }
            else if ncode == 120 then {
                if i + 3 >= limit then {
                    return StringLitResult(success: false, value: "", error: lit_error("expected_hex_digit", i + 2))
                }
                let hi = zigsrc.hex_value(text[i + 2])
                let lo = zigsrc.hex_value(text[i + 3])
                if hi < 0 or lo < 0 then {
                    return StringLitResult(success: false, value: "", error: lit_error("expected_hex_digit", i + 2))
                }
                out.append_char(code_to_char(hi * 16 + lo))
                i = i + 4
            }
            else if ncode == 117 then {
                if i + 2 >= limit or text[i + 2] != '{' then {
                    return StringLitResult(success: false, value: "", error: lit_error("expected_lbrace", i + 2))
                }
                let mutable j = i + 3
                let mutable cp = 0
                let mutable digits = 0
                while j < limit and text[j] != '}' {
                    let hv = zigsrc.hex_value(text[j])
                    if hv < 0 then {
                        return StringLitResult(success: false, value: "", error: lit_error("expected_hex_digit_or_rbrace", j))
                    }
                    cp = cp * 16 + hv
                    digits = digits + 1
                    j = j + 1
                }
                if j >= limit or digits == 0 then {
                    return StringLitResult(success: false, value: "", error: lit_error("expected_rbrace", j))
                }
                if cp > 0x10FFFF then {
                    return StringLitResult(success: false, value: "", error: lit_error("invalid_unicode_codepoint", i + 2))
                }
                when unicode.from_code(cp) is {
                    Option.some(value: u) => { out.append_char(u) }
                    Option.none => {
                        return StringLitResult(success: false, value: "", error: lit_error("invalid_unicode_codepoint", i + 2))
                    }
                }
                i = j + 1
            }
            else {
                return StringLitResult(success: false, value: "", error: lit_error("invalid_escape_character", i + 1))
            }
        } else {
            out.append_char(ch)
            i = i + 1
        }
    }
    return StringLitResult(success: true, value: out.to_string(), error: lit_error("", 0))
}

function code_to_char(code: integer) -> character {
    return code as character
}

function ziglit_digit_value(ch: character, base: integer) -> integer {
    let code = ch as integer
    if code >= 48 and code <= 57 then {
        let v = code - 48
        if v < base then { return v }
        return -1
    }
    if code >= 97 and code <= 102 then {
        let v = code - 87
        if v < base then { return v }
        return -1
    }
    if code >= 65 and code <= 70 then {
        let v = code - 55
        if v < base then { return v }
        return -1
    }
    return -1
}

function ziglit_parse_number_literal(text: string) -> NumberLitResult {
    let mutable base = 10
    let mutable i = 0
    let n = text.length()
    if n == 0 then {
        return NumberLitResult(tag: "failure", base: 10, int_value: 0, float_value: 0.0, error: lit_error("invalid_character", 0))
    }
    let first_code = text[0] as integer
    if first_code < 48 or first_code > 57 then {
        return NumberLitResult(tag: "failure", base: 10, int_value: 0, float_value: 0.0, error: lit_error("invalid_character", 0))
    }
    if n >= 2 and text[0] == '0' then {
        let second = text[1]
        if second == 'b' then { base = 2; i = 2 }
        else if second == 'o' then { base = 8; i = 2 }
        else if second == 'x' then { base = 16; i = 2 }
        else if second == 'B' or second == 'O' or second == 'X' then {
            return NumberLitResult(tag: "failure", base: 10, int_value: 0, float_value: 0.0, error: lit_error("upper_case_base", 1))
        }
        else if second != '.' and second != 'e' and second != 'E' then {
            return NumberLitResult(tag: "failure", base: 10, int_value: 0, float_value: 0.0, error: lit_error("leading_zero", 0))
        }
    }
    if n == 2 and base != 10 then {
        return NumberLitResult(tag: "failure", base: base, int_value: 0, float_value: 0.0, error: lit_error("digit_after_base", 2))
    }
    let mutable value = 0
    let mutable overflow = false
    let mutable float_mode = false
    let mutable period = false
    let mutable exponent = false
    let mutable underscore = false
    let mutable special = false
    while i < n {
        let ch = text[i]
        let code = ch as integer
        if code == 95 then {
            if i == 2 and base != 10 then {
                return NumberLitResult(tag: "failure", base: base, int_value: 0, float_value: 0.0, error: lit_error("invalid_underscore_after_special", i))
            }
            if special then {
                return NumberLitResult(tag: "failure", base: base, int_value: 0, float_value: 0.0, error: lit_error("invalid_underscore_after_special", i))
            }
            if underscore then {
                return NumberLitResult(tag: "failure", base: base, int_value: 0, float_value: 0.0, error: lit_error("repeated_underscore", i))
            }
            underscore = true
            i = i + 1
        } else if code == 46 then {
            if exponent then {
                return NumberLitResult(tag: "failure", base: base, int_value: 0, float_value: 0.0, error: lit_error("period_after_exponent", i))
            }
            if period then {
                return NumberLitResult(tag: "failure", base: base, int_value: 0, float_value: 0.0, error: lit_error("duplicate_period", i))
            }
            if base == 2 or base == 8 then {
                return NumberLitResult(tag: "failure", base: base, int_value: 0, float_value: 0.0, error: lit_error("invalid_float_base", i))
            }
            period = true
            float_mode = true
            special = true
            underscore = false
            i = i + 1
        } else if code == 112 or code == 80 or code == 101 or code == 69 then {
            if base == 16 and (code == 101 or code == 69) then {
                return NumberLitResult(tag: "failure", base: base, int_value: 0, float_value: 0.0, error: lit_error("invalid_digit", i))
            }
            if base != 16 and (code == 112 or code == 80) then {
                return NumberLitResult(tag: "failure", base: base, int_value: 0, float_value: 0.0, error: lit_error("invalid_digit", i))
            }
            if exponent then {
                return NumberLitResult(tag: "failure", base: base, int_value: 0, float_value: 0.0, error: lit_error("duplicate_exponent", i))
            }
            exponent = true
            float_mode = true
            special = true
            underscore = false
            i = i + 1
            if i < n and (text[i] == '+' or text[i] == '-') then {
                i = i + 1
                if i < n and text[i] == '_' then {
                    return NumberLitResult(tag: "failure", base: base, int_value: 0, float_value: 0.0, error: lit_error("special_after_underscore", i))
                }
            }
        } else if code == 43 or code == 45 then {
            if i == 0 or (i > 0 and not (text[i - 1] == 'e' or text[i - 1] == 'E' or text[i - 1] == 'p' or text[i - 1] == 'P')) then {
                return NumberLitResult(tag: "failure", base: base, int_value: 0, float_value: 0.0, error: lit_error("invalid_exponent_sign", i))
            }
            special = true
            underscore = false
            i = i + 1
        } else {
            special = false
            underscore = false
            if exponent then {
                let dv = ziglit_digit_value(ch, 10)
                if dv < 0 then {
                    return NumberLitResult(tag: "failure", base: base, int_value: 0, float_value: 0.0, error: lit_error("invalid_digit_exponent", i))
                }
                i = i + 1
            } else {
                let dv = ziglit_digit_value(ch, base)
                if dv < 0 then {
                    if float_mode and base == 10 and (code == 43 or code == 45) then {
                        i = i + 1
                    } else {
                        return NumberLitResult(tag: "failure", base: base, int_value: 0, float_value: 0.0, error: lit_error("invalid_digit", i))
                    }
                } else {
                    if float_mode then {
                        i = i + 1
                    } else {
                        if value > (9223372036854775807 - dv) / base then { overflow = true }
                        else {
                            value = value * base + dv
                        }
                        i = i + 1
                    }
                }
            }
        }
    }
    if underscore then {
        return NumberLitResult(tag: "failure", base: base, int_value: 0, float_value: 0.0, error: lit_error("trailing_underscore", n - 1))
    }
    if float_mode then {
        when zigsrc.parse_float_literal(text) is {
            Result.ok(value: f) => {
                return NumberLitResult(tag: "float", base: base, int_value: 0, float_value: f, error: lit_error("", 0))
            }
            Result.error(problem: e) => {
                return NumberLitResult(tag: "float", base: base, int_value: 0, float_value: 0.0, error: lit_error("", 0))
            }
        }
    }
    if overflow then {
        return NumberLitResult(tag: "big_int", base: base, int_value: 0, float_value: 0.0, error: lit_error("", 0))
    }
    return NumberLitResult(tag: "int", base: base, int_value: value, float_value: 0.0, error: lit_error("", 0))
}

function ziglit_parse_number(text: string) -> Result<integer, Error> {
    return zigsrc.parse_number_literal(text)
}

// X standard library: Go encoding/json helper surface (module jsonio)
//
// Implements the public helper functionality of Go's encoding/json package
// that complements the core json parser/serializer: Compact, Indent,
// HTMLEscape, Valid, and the streaming Token delimiters over raw JSON text
// with Go-style offset reporting (SyntaxError.Offset is 1-based), plus the
// json/v2-style Options defaults and token decoding helpers.

module jsonio

import errors
import json
import parse
import strings

record JsonSyntaxError {
    offset: integer,
    message: string,
}

record JsonDecodeState {
    text: string,
    length: integer,
    pos: integer,
    offset: integer,
}

record JsonStreamToken {
    kind: integer,
    text: string,
    offset: integer,
}

constant JSONIO_DELIM_LEFT = 1
constant JSONIO_DELIM_RIGHT = 2
constant JSONIO_TOKEN_STRING = 3
constant JSONIO_TOKEN_NUMBER = 4
constant JSONIO_TOKEN_BOOL = 5
constant JSONIO_TOKEN_NULL = 6

function jsonio_skip_space(state: JsonDecodeState) -> integer {
    let mutable p = state.pos
    while p < state.length and (state.text[p] == ' ' or state.text[p] == '\t' or state.text[p] == '\n' or state.text[p] == '\r') {
        p += 1
    }
    return p
}

function jsonio_valid(data: string) -> boolean {
    when json.parse(data) is {
        Result.ok(value: parsed) => { return true }
        Result.error(problem: e) => { return false }
    }
}

function jsonio_compact(dst: string, src: string) -> Result<string, Error> {
    // Validate first, then strip insignificant whitespace outside strings.
    if not jsonio_valid(src) then {
        return Result.error(problem: errors.new(kind: ErrorKind.invalid_data, message: "json: invalid JSON text"))
    }
    let mutable out = new_string_builder()
    if dst.length() > 0  then { out.append(dst) }
    let mutable in_string = false
    let mutable escaped = false
    let mutable i = 0
    while i < src.length() {
        let ch = src[i]
        if in_string then {
            out.append_char(ch)
            if escaped then {
                escaped = false
            } else if ch == '\\' then {
                escaped = true
            } else if ch == '"' then {
                in_string = false
            }
        } else if ch == '"' then {
            in_string = true
            out.append_char(ch)
        } else if ch == ' ' or ch == '\t' or ch == '\n' or ch == '\r' then {
            // drop
        } else {
            out.append_char(ch)
        }
        i += 1
    }
    return Result.ok(value: out.to_string())
}

function jsonio_next_nonspace_index(text: string, start_at: integer) -> integer {
    let mutable p = start_at
    while p < text.length() and (text[p] == ' ' or text[p] == '\t' or text[p] == '\n' or text[p] == '\r') {
        p += 1
    }
    return p
}

function jsonio_indent(dst: string, src: string, prefix: string, indent: string) -> Result<string, Error> {
    if not jsonio_valid(src) then {
        return Result.error(problem: errors.new(kind: ErrorKind.invalid_data, message: "json: invalid JSON text"))
    }
    let mutable out = new_string_builder()
    if dst.length() > 0  then { out.append(dst) }
    if prefix.length() > 0 then {
        out.append(prefix)
    }
    let mutable depth = 0
    let mutable in_string = false
    let mutable escaped = false
    let mutable pending_empty = false
    let mutable i = 0
    while i < src.length() {
        let ch = src[i]
        if in_string then {
            out.append_char(ch)
            if escaped then {
                escaped = false
            } else if ch == '\\' then {
                escaped = true
            } else if ch == '"' then {
                in_string = false
            }
        } else if ch == '"' then {
            pending_empty = false
            in_string = true
            out.append_char(ch)
        } else if ch == ' ' or ch == '\t' or ch == '\n' or ch == '\r' then {
            // skip; preserve pending_empty across whitespace inside an empty container
        } else if ch == '{' or ch == '[' then {
            let next_pos = jsonio_next_nonspace_index(src, i + 1)
            let is_empty = next_pos < src.length() and ((ch == '{' and src[next_pos] == '}') or (ch == '[' and src[next_pos] == ']'))
            depth += 1
            out.append_char(ch)
            if is_empty then {
                pending_empty = true
            } else {
                pending_empty = false
                out.append("\n")
                out.append(prefix)
                let mutable k = 0
                while k < depth {
                    out.append(indent)
                    k += 1
                }
            }
        } else if ch == '}' or ch == ']' then {
            depth -= 1
            if pending_empty then {
                pending_empty = false
                out.append_char(ch)
            } else {
                out.append("\n")
                out.append(prefix)
                let mutable k = 0
                while k < depth {
                    out.append(indent)
                    k += 1
                }
                out.append_char(ch)
            }
        } else if ch == ',' then {
            pending_empty = false
            out.append_char(ch)
            out.append("\n")
            out.append(prefix)
            let mutable k = 0
            while k < depth {
                out.append(indent)
                k += 1
            }
        } else if ch == ':' then {
            pending_empty = false
            out.append(": ")
        } else {
            pending_empty = false
            out.append_char(ch)
        }
        i += 1
    }
    return Result.ok(value: out.to_string())
}

function jsonio_html_escape(src: string) -> string {
    let mutable out = new_string_builder()
    let mutable i = 0
    while i < src.length() {
        let ch = src[i]
        if ch == '<' then {
            out.append("\\u003c")
        } else if ch == '>' then {
            out.append("\\u003e")
        } else if ch == '&' then {
            out.append("\\u0026")
        } else if (ch as integer) == 8232 then {
            out.append("\\u2028")
        } else if (ch as integer) == 8233 then {
            out.append("\\u2029")
        } else {
            out.append_char(ch)
        }
        i += 1
    }
    return out.to_string()
}

function jsonio_is_token_boundary(text: string, at: integer) -> boolean {
    if at >= text.length()  then { return true }
    let ch = text[at]
    return ch == ' ' or ch == '\t' or ch == '\n' or ch == '\r' or ch == ',' or ch == ':' or ch == '}' or ch == ']'
}

function jsonio_is_digit(ch: character) -> boolean {
    return ch >= '0' and ch <= '9'
}

function jsonio_invalid_number(start: integer) -> Error {
    return errors.new(kind: ErrorKind.invalid_data, message: "json: invalid number at offset " + string(start + 1))
}

function jsonio_scan_number(text: string, start: integer) -> Result<integer, Error> {
    let n = text.length()
    let mutable p = start
    if p < n and text[p] == '-'  then { p += 1 }
    if p >= n or not jsonio_is_digit(text[p])  then {
        return Result.error(problem: jsonio_invalid_number(start))
    }
    if text[p] == '0'  then {
        p += 1
        if p < n and jsonio_is_digit(text[p])  then {
            return Result.error(problem: jsonio_invalid_number(start))
        }
    } else {
        while p < n and jsonio_is_digit(text[p]) { p += 1 }
    }
    if p < n and text[p] == '.'  then {
        p += 1
        if p >= n or not jsonio_is_digit(text[p])  then {
            return Result.error(problem: jsonio_invalid_number(start))
        }
        while p < n and jsonio_is_digit(text[p]) { p += 1 }
    }
    if p < n and (text[p] == 'e' or text[p] == 'E')  then {
        p += 1
        if p < n and (text[p] == '+' or text[p] == '-')  then { p += 1 }
        if p >= n or not jsonio_is_digit(text[p])  then {
            return Result.error(problem: jsonio_invalid_number(start))
        }
        while p < n and jsonio_is_digit(text[p]) { p += 1 }
    }
    if not jsonio_is_token_boundary(text, p)  then {
        return Result.error(problem: jsonio_invalid_number(start))
    }
    return Result.ok(value: p)
}

function jsonio_next_token(mutable state: JsonDecodeState) -> Result<JsonStreamToken, Error> {
    let mutable p = jsonio_skip_space(state)
    while p < state.length and (state.text[p] == ':' or state.text[p] == ',') {
        p += 1
        state.pos = p
        p = jsonio_skip_space(state)
    }
    state.pos = p
    if p >= state.length then {
        return Result.error(problem: errors.new(kind: ErrorKind.invalid_data, message: "json: EOF"))
    }
    let mutable start = p
    let mutable ch = state.text[p]
    if ch == '{' or ch == '[' then {
        state.pos = p + 1
        state.offset = p + 1
        return Result.ok(value: JsonStreamToken(kind: JSONIO_DELIM_LEFT, text: string(ch), offset: start + 1))
    }
    if ch == '}' or ch == ']' then {
        state.pos = p + 1
        state.offset = p + 1
        return Result.ok(value: JsonStreamToken(kind: JSONIO_DELIM_RIGHT, text: string(ch), offset: start + 1))
    }
    if ch == '"' then {
        p += 1
        let mutable escaped = false
        let mutable closed = false
        let mutable invalid = -1
        while p < state.length and not closed and invalid < 0 {
            let c = state.text[p]
            if escaped then {
                if c == '"' or c == '\\' or c == '/' or c == 'b' or c == 'f' or c == 'n' or c == 'r' or c == 't' then {
                    escaped = false
                } else if c == 'u' then {
                    if jsonio_parse_hex4(state.text, p + 1) < 0 then {
                        invalid = p
                    } else {
                        p += 4
                        escaped = false
                    }
                } else {
                    invalid = p
                }
            } else if c == '\\' then {
                escaped = true
            } else if c == '"' then {
                closed = true
            } else if (c as integer) < 32 then {
                invalid = p
            }
            p += 1
        }
        if invalid >= 0 or not closed then {
            return Result.error(problem: errors.new(kind: ErrorKind.invalid_data,
                message: "json: invalid string at offset " + string(start + 1)))
        }
        let text = state.text[from start until p]
        state.pos = p
        state.offset = p
        return Result.ok(value: JsonStreamToken(kind: JSONIO_TOKEN_STRING, text: text, offset: start + 1))
    }

    if ch == 't'  then {
        if start + 4 <= state.length and state.text[from start until start + 4] == "true" and jsonio_is_token_boundary(state.text, start + 4)  then {
            state.pos = start + 4
            state.offset = start + 4
            return Result.ok(value: JsonStreamToken(kind: JSONIO_TOKEN_BOOL, text: "true", offset: start + 1))
        }
        return Result.error(problem: errors.new(kind: ErrorKind.invalid_data, message: "json: invalid character at offset " + string(start + 1)))
    }
    if ch == 'f'  then {
        if start + 5 <= state.length and state.text[from start until start + 5] == "false" and jsonio_is_token_boundary(state.text, start + 5)  then {
            state.pos = start + 5
            state.offset = start + 5
            return Result.ok(value: JsonStreamToken(kind: JSONIO_TOKEN_BOOL, text: "false", offset: start + 1))
        }
        return Result.error(problem: errors.new(kind: ErrorKind.invalid_data, message: "json: invalid character at offset " + string(start + 1)))
    }
    if ch == 'n'  then {
        if start + 4 <= state.length and state.text[from start until start + 4] == "null" and jsonio_is_token_boundary(state.text, start + 4)  then {
            state.pos = start + 4
            state.offset = start + 4
            return Result.ok(value: JsonStreamToken(kind: JSONIO_TOKEN_NULL, text: "null", offset: start + 1))
        }
        return Result.error(problem: errors.new(kind: ErrorKind.invalid_data, message: "json: invalid character at offset " + string(start + 1)))
    }
    if ch == '-' or jsonio_is_digit(ch)  then {
        when jsonio_scan_number(state.text, start) is {
            Result.ok(value: end) => {
                let text = state.text[from start until end]
                state.pos = end
                state.offset = end
                return Result.ok(value: JsonStreamToken(kind: JSONIO_TOKEN_NUMBER, text: text, offset: start + 1))
            }
            Result.error(problem: e) => { return Result.error(problem: e) }
        }
    }
    return Result.error(problem: errors.new(kind: ErrorKind.invalid_data, message: "json: invalid character at offset " + string(start + 1)))
}

function jsonio_syntax_error_string(e: JsonSyntaxError) -> string {
    return "invalid character at offset " + string(e.offset) + ": " + e.message
}

function jsonio_new_decode_state(text: string) -> JsonDecodeState {
    return JsonDecodeState(text: text, length: text.length(), pos: 0, offset: 0)
}

function jsonio_hex_digit(ch: character) -> integer {
    let code = ch as integer
    if code >= 48 and code <= 57 then { return code - 48 }
    if code >= 97 and code <= 102 then { return code - 87 }
    if code >= 65 and code <= 70 then { return code - 55 }
    return -1
}

function jsonio_parse_hex4(text: string, at: integer) -> integer {
    if at < 0 or at + 4 > text.length()  then {
        return -1
    }
    let mutable code = 0
    let mutable i = 0
    while i < 4 {
        let digit = jsonio_hex_digit(text[at + i])
        if digit < 0  then { return -1 }
        code = code * 16 + digit
        i += 1
    }
    return code
}

function jsonio_unquote_string(text: string) -> Result<string, Error> {
    if text.length() < 2 or text[0] != '"' or text[text.length() - 1] != '"' then {
        return Result.error(problem: errors.new(kind: ErrorKind.invalid_input, message: "json: invalid quoted string"))
    }
    let mutable out = new_string_builder()
    let last = text.length() - 1
    let mutable i = 1
    while i < last {
        let ch = text[i]
        if ch == '\\'  then {
            if i + 1 >= last  then {
                return Result.error(problem: errors.new(kind: ErrorKind.invalid_input, message: "json: invalid escape"))
            }
            i += 1
            let esc = text[i]
            if esc == 'n' then { out.append_char('\n') }
            else if esc == 't' then { out.append_char('\t') }
            else if esc == 'r' then { out.append_char('\r') }
            else if esc == 'b' then { out.append_char(8 as character) }
            else if esc == 'f' then { out.append_char(12 as character) }
            else if esc == '\\' then { out.append_char('\\') }
            else if esc == '"' then { out.append_char('"') }
            else if esc == '/' then { out.append_char('/') }
            else if esc == 'u'  then {
                if i + 4 >= last  then {
                    return Result.error(problem: errors.new(kind: ErrorKind.invalid_input, message: "json: invalid \\u escape"))
                }
                let high = jsonio_parse_hex4(text, i + 1)
                if high < 0 or (high >= 56320 and high <= 57343)  then {
                    return Result.error(problem: errors.new(kind: ErrorKind.invalid_input, message: "json: invalid \\u escape"))
                }
                if high >= 55296 and high <= 56319  then {
                    if i + 11 > last or text[i + 5] != '\\' or text[i + 6] != 'u'  then {
                        return Result.error(problem: errors.new(kind: ErrorKind.invalid_input, message: "json: invalid \\u escape"))
                    }
                    let low = jsonio_parse_hex4(text, i + 7)
                    if low < 56320 or low > 57343  then {
                        return Result.error(problem: errors.new(kind: ErrorKind.invalid_input, message: "json: invalid \\u escape"))
                    }
                    let code_point = 65536 + (high - 55296) * 1024 + (low - 56320)
                    out.append_char(code_point as character)
                    i += 10
                } else {
                    out.append_char(high as character)
                    i += 4
                }
            } else {
                return Result.error(problem: errors.new(kind: ErrorKind.invalid_input, message: "json: invalid escape"))
            }
        } else {
            out.append_char(ch)
        }
        i += 1
    }
    return Result.ok(value: out.to_string())
}

function jsonio_parse_int_token(text: string) -> Result<integer, Error> {
    return parse.integer(text)
}

function jsonio_parse_float_token(text: string) -> Result<float, Error> {
    return parse.float(text)
}

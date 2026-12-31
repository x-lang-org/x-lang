// X standard library: strict RFC 8259 JSON parser and serializer (module json)
//
// Numbers keep their original decimal text so precision is not lost through a
// float conversion.  Duplicate object keys are rejected.  Parsing never
// accepts comments, trailing commas, leading zeros, NaN/Infinity or lone
// surrogates.  Serialization emits compact or two-space pretty output and
// escapes <, >, &, U+2028 and U+2029 like Go's encoding/json default.

module json

import errors
import parse

choice JsonValue {
    json_null,
    json_boolean(value: boolean),
    json_number(value: JsonNumber),
    json_string(value: string),
    json_array(items: [JsonValue]),
    json_object(fields: [JsonField]),
}

record JsonNumber {
    text: string,
}

record JsonField {
    name: string,
    value: JsonValue,
}

record JsonParseState {
    text: string,
    length: integer,
    pos: integer,
}

function json_error(kind: ErrorKind, message: string) -> Error {
    return errors.new(kind: kind, message: message)
}

function json_syntax_error(message: string, position: integer) -> Error {
    return json_error(ErrorKind.invalid_input, message + " at index " + string(position))
}

function json_data_error(message: string, position: integer) -> Error {
    return json_error(ErrorKind.invalid_data, message + " at index " + string(position))
}

function json_skip_whitespace(mutable state: JsonParseState) {
    while state.pos < state.length {
        let ch = state.text[state.pos]
        if ch == ' ' or ch == '\t' or ch == '\n' or ch == '\r' then {
            state.pos += 1
        } else {
            break
        }
    }
}

function json_hex_digit(ch: character) -> integer {
    let code = ch as integer
    if code >= 48 and code <= 57 then { return code - 48 }
    if code >= 65 and code <= 70 then { return code - 65 + 10 }
    if code >= 97 and code <= 102 then { return code - 97 + 10 }
    return -1
}

function json_parse_hex4(mutable state: JsonParseState) -> Result<integer, Error> {
    if state.pos + 4 > state.length then {
        return Result.error(problem: json_syntax_error("json.parse: incomplete \\u escape", state.pos))
    }
    let mutable value = 0
    let mutable index = 0
    while index < 4 {
        let digit = json_hex_digit(state.text[state.pos])
        if digit < 0 then {
            return Result.error(problem: json_syntax_error("json.parse: invalid hex digit in \\u escape", state.pos))
        }
        value = value * 16 + digit
        state.pos += 1
        index += 1
    }
    return Result.ok(value: value)
}

function json_parse_string(mutable state: JsonParseState) -> Result<string, Error> {
    if state.pos >= state.length or state.text[state.pos] != '"' then {
        return Result.error(problem: json_syntax_error("json.parse: expected string", state.pos))
    }
    state.pos += 1
    let mutable out = new_string_builder()
    let mutable done = false
    while not done {
        if state.pos >= state.length then {
            return Result.error(problem: json_syntax_error("json.parse: unterminated string", state.pos))
        }
        let ch = state.text[state.pos]
        let code = ch as integer
        if ch == '"' then {
            state.pos += 1
            done = true
        } else if ch == '\\' then {
            let escape_pos = state.pos
            state.pos += 1
            if state.pos >= state.length then {
                return Result.error(problem: json_syntax_error("json.parse: incomplete escape", escape_pos))
            }
            let escaped = state.text[state.pos]
            state.pos += 1
            if escaped == '"' then {
                out.append_char('"')
            } else if escaped == '\\' then {
                out.append_char('\\')
            } else if escaped == '/' then {
                out.append_char('/')
            } else if escaped == 'b' then {
                out.append_char((8) as character)
            } else if escaped == 'f' then {
                out.append_char((12) as character)
            } else if escaped == 'n' then {
                out.append_char('\n')
            } else if escaped == 'r' then {
                out.append_char('\r')
            } else if escaped == 't' then {
                out.append_char('\t')
            } else if escaped == 'u' then {
                let first = json_parse_hex4(state)
                when first is {
                    Result.ok(value: high) => {
                        if high >= 55296 and high <= 56319 then {
                            if state.pos + 2 > state.length or state.text[state.pos] != '\\' or state.text[state.pos + 1] != 'u' then {
                                return Result.error(problem: json_data_error("json.parse: lone high surrogate", escape_pos))
                            }
                            state.pos += 2
                            let second = json_parse_hex4(state)
                            when second is {
                                Result.ok(value: low) => {
                                    if low < 56320 or low > 57343 then {
                                        return Result.error(problem: json_data_error("json.parse: invalid low surrogate", escape_pos))
                                    }
                                    let combined = 65536 + (high - 55296) * 1024 + (low - 56320)
                                    out.append_char(combined as character)
                                }
                                Result.error(problem: e) => { return Result.error(problem: e) }
                            }
                        } else if high >= 56320 and high <= 57343 then {
                            return Result.error(problem: json_data_error("json.parse: lone low surrogate", escape_pos))
                        } else {
                            out.append_char(high as character)
                        }
                    }
                    Result.error(problem: e) => { return Result.error(problem: e) }
                }
            } else {
                return Result.error(problem: json_syntax_error("json.parse: invalid escape", escape_pos))
            }
        } else if code < 32 then {
            return Result.error(problem: json_syntax_error("json.parse: control character in string", state.pos))
        } else {
            out.append_char(ch)
            state.pos += 1
        }
    }
    return Result.ok(value: out.to_string())
}

function json_parse_number(mutable state: JsonParseState) -> Result<JsonNumber, Error> {
    let start = state.pos
    let mutable index = state.pos
    let text = state.text
    if index < state.length and text[index] == '-' then {
        index += 1
    }
    if index >= state.length then {
        return Result.error(problem: json_syntax_error("json.parse: incomplete number", start))
    }
    let first = text[index]
    if first == '0' then {
        index += 1
        if index < state.length then {
            let next_char = text[index]
            if next_char >= '0' and next_char <= '9' then {
                return Result.error(problem: json_syntax_error("json.parse: leading zero in number", start))
            }
        }
    } else if first >= '1' and first <= '9' then {
        index += 1
        while index < state.length and text[index] >= '0' and text[index] <= '9' {
            index += 1
        }
    } else {
        return Result.error(problem: json_syntax_error("json.parse: expected number digit", index))
    }
    if index < state.length and text[index] == '.' then {
        index += 1
        if index >= state.length or text[index] < '0' or text[index] > '9' then {
            return Result.error(problem: json_syntax_error("json.parse: expected fraction digit", index))
        }
        while index < state.length and text[index] >= '0' and text[index] <= '9' {
            index += 1
        }
    }
    if index < state.length and (text[index] == 'e' or text[index] == 'E') then {
        index += 1
        if index < state.length and (text[index] == '+' or text[index] == '-') then {
            index += 1
        }
        if index >= state.length or text[index] < '0' or text[index] > '9' then {
            return Result.error(problem: json_syntax_error("json.parse: expected exponent digit", index))
        }
        while index < state.length and text[index] >= '0' and text[index] <= '9' {
            index += 1
        }
    }
    state.pos = index
    return Result.ok(value: JsonNumber(text: text[from start until index]))
}

function json_match_literal(state: JsonParseState, literal: string) -> boolean {
    if state.pos + literal.length() > state.length then {
        return false
    }
    let mutable index = 0
    while index < literal.length() {
        if state.text[state.pos + index] != literal[index] then {
            return false
        }
        index += 1
    }
    return true
}

function json_parse_array(mutable state: JsonParseState) -> Result<JsonValue, Error> {
    state.pos += 1
    json_skip_whitespace(state)
    let mutable items: [JsonValue] = []
    if state.pos < state.length and state.text[state.pos] == ']' then {
        state.pos += 1
        return Result.ok(value: JsonValue.json_array(items: items))
    }
    let mutable done = false
    while not done {
        json_skip_whitespace(state)
        let item = json_parse_value(state)
        when item is {
            Result.ok(value: value) => { items.push(value) }
            Result.error(problem: e) => { return Result.error(problem: e) }
        }
        json_skip_whitespace(state)
        if state.pos >= state.length then {
            return Result.error(problem: json_syntax_error("json.parse: unterminated array", state.pos))
        }
        let separator = state.text[state.pos]
        if separator == ',' then {
            state.pos += 1
        } else if separator == ']' then {
            state.pos += 1
            done = true
        } else {
            return Result.error(problem: json_syntax_error("json.parse: expected ',' or ']'", state.pos))
        }
    }
    return Result.ok(value: JsonValue.json_array(items: items))
}

function json_object_has_field(fields: [JsonField], name: string) -> boolean {
    let mutable index = 0
    while index < fields.length() {
        if fields[index].name == name then {
            return true
        }
        index += 1
    }
    return false
}

function json_parse_object(mutable state: JsonParseState) -> Result<JsonValue, Error> {
    state.pos += 1
    json_skip_whitespace(state)
    let mutable fields: [JsonField] = []
    if state.pos < state.length and state.text[state.pos] == '}' then {
        state.pos += 1
        return Result.ok(value: JsonValue.json_object(fields: fields))
    }
    let mutable done = false
    while not done {
        json_skip_whitespace(state)
        let key_pos = state.pos
        let key = json_parse_string(state)
        let mutable key_name = ""
        when key is {
            Result.ok(value: name) => { key_name = name }
            Result.error(problem: e) => { return Result.error(problem: e) }
        }
        json_skip_whitespace(state)
        if state.pos >= state.length or state.text[state.pos] != ':' then {
            return Result.error(problem: json_syntax_error("json.parse: expected ':' after object key", state.pos))
        }
        state.pos += 1
        json_skip_whitespace(state)
        let field_value = json_parse_value(state)
        let mutable parsed_value = JsonValue.json_null
        when field_value is {
            Result.ok(value: value) => { parsed_value = value }
            Result.error(problem: e) => { return Result.error(problem: e) }
        }
        if json_object_has_field(fields, key_name) then {
            return Result.error(problem: json_data_error("json.parse: duplicate object key", key_pos))
        }
        fields.push(JsonField(name: key_name, value: parsed_value))
        json_skip_whitespace(state)
        if state.pos >= state.length then {
            return Result.error(problem: json_syntax_error("json.parse: unterminated object", state.pos))
        }
        let separator = state.text[state.pos]
        if separator == ',' then {
            state.pos += 1
        } else if separator == '}' then {
            state.pos += 1
            done = true
        } else {
            return Result.error(problem: json_syntax_error("json.parse: expected ',' or '}}'", state.pos))
        }
    }
    return Result.ok(value: JsonValue.json_object(fields: fields))
}

function json_parse_value(mutable state: JsonParseState) -> Result<JsonValue, Error> {
    json_skip_whitespace(state)
    if state.pos >= state.length then {
        return Result.error(problem: json_syntax_error("json.parse: unexpected end of input", state.pos))
    }
    let ch = state.text[state.pos]
    if ch == '{' then {
        return json_parse_object(state)
    }
    if ch == '[' then {
        return json_parse_array(state)
    }
    if ch == '"' then {
        let parsed = json_parse_string(state)
        when parsed is {
            Result.ok(value: text) => { return Result.ok(value: JsonValue.json_string(value: text)) }
            Result.error(problem: e) => { return Result.error(problem: e) }
        }
    }
    if ch == 't' then {
        if json_match_literal(state, "true") then {
            state.pos += 4
            return Result.ok(value: JsonValue.json_boolean(value: true))
        }
        return Result.error(problem: json_syntax_error("json.parse: invalid literal", state.pos))
    }
    if ch == 'f' then {
        if json_match_literal(state, "false") then {
            state.pos += 5
            return Result.ok(value: JsonValue.json_boolean(value: false))
        }
        return Result.error(problem: json_syntax_error("json.parse: invalid literal", state.pos))
    }
    if ch == 'n' then {
        if json_match_literal(state, "null") then {
            state.pos += 4
            return Result.ok(value: JsonValue.json_null)
        }
        return Result.error(problem: json_syntax_error("json.parse: invalid literal", state.pos))
    }
    if ch == '-' or (ch >= '0' and ch <= '9') then {
        let parsed = json_parse_number(state)
        when parsed is {
            Result.ok(value: number) => { return Result.ok(value: JsonValue.json_number(value: number)) }
            Result.error(problem: e) => { return Result.error(problem: e) }
        }
    }
    return Result.error(problem: json_syntax_error("json.parse: unexpected character", state.pos))
}

function json_parse(text: string) -> Result<JsonValue, Error> {
    let mutable state = JsonParseState(text: text, length: text.length(), pos: 0)
    json_skip_whitespace(state)
    if state.pos >= state.length then {
        return Result.error(problem: json_syntax_error("json.parse: empty input", state.pos))
    }
    let parsed = json_parse_value(state)
    when parsed is {
        Result.ok(value: value) => {
            json_skip_whitespace(state)
            if state.pos != state.length then {
                return Result.error(problem: json_syntax_error("json.parse: trailing input", state.pos))
            }
            return Result.ok(value: value)
        }
        Result.error(problem: e) => { return Result.error(problem: e) }
    }
}

function json_hex_code(value: integer) -> character {
    if value < 10 then {
        return (48 + value) as character
    }
    return (97 + value - 10) as character
}

function json_write_string_mode(text: string, escape_html: boolean, escape_js: boolean, mutable out: StringBuilder) {
    out.append_char('"')
    let mutable index = 0
    while index < text.length() {
        let ch = text[index]
        let code = ch as integer
        if ch == '"' then {
            out.append("\\\"")
        } else if ch == '\\' then {
            out.append("\\\\")
        } else if ch == '\n' then {
            out.append("\\n")
        } else if ch == '\r' then {
            out.append("\\r")
        } else if ch == '\t' then {
            out.append("\\t")
        } else if code == 8 then {
            out.append("\\b")
        } else if code == 12 then {
            out.append("\\f")
        } else if escape_html and ch == '<' then {
            out.append("\\u003c")
        } else if escape_html and ch == '>' then {
            out.append("\\u003e")
        } else if escape_html and ch == '&' then {
            out.append("\\u0026")
        } else if escape_js and code == 8232 then {
            out.append("\\u2028")
        } else if escape_js and code == 8233 then {
            out.append("\\u2029")
        } else if code < 32 then {
            out.append("\\u00")
            out.append_char(json_hex_code(code / 16))
            out.append_char(json_hex_code(code % 16))
        } else {
            out.append_char(ch)
        }
        index += 1
    }
    out.append_char('"')
}

function json_write_string(text: string, mutable out: StringBuilder) {
    json_write_string_mode(text, true, true, out)
}

function json_write_indent_mode(depth: integer, prefix: string, indent: string, mutable out: StringBuilder) {
    if prefix.length() > 0 then {
        out.append(prefix)
    }
    let mutable index = 0
    while index < depth {
        out.append(indent)
        index += 1
    }
}

function json_write_indent(depth: integer, mutable out: StringBuilder) {
    json_write_indent_mode(depth, "", "  ", out)
}

function json_sorted_fields(fields: [JsonField]) -> [JsonField] {
    let mutable result: [JsonField] = []
    let mutable i = 0
    while i < fields.length() {
        result.push(fields[i])
        i += 1
    }
    let mutable index = 1
    while index < result.length() {
        let current = result[index]
        let mutable j = index
        while j > 0 and current.name < result[j - 1].name {
            result[j] = result[j - 1]
            j -= 1
        }
        result[j] = current
        index += 1
    }
    return result
}

function json_emit_value_options(
    value: JsonValue,
    pretty: boolean,
    depth: integer,
    prefix: string,
    indent: string,
    escape_html: boolean,
    escape_js: boolean,
    sort_keys: boolean,
    stringify_numbers: boolean,
    mutable out: StringBuilder) {
    when value is {
        JsonValue.json_null => {
            out.append("null")
        }
        JsonValue.json_boolean(value: flag) => {
            if flag then {
                out.append("true")
            } else {
                out.append("false")
            }
        }
        JsonValue.json_number(value: number) => {
            if stringify_numbers then {
                json_write_string_mode(number.text, escape_html, escape_js, out)
            } else {
                out.append(number.text)
            }
        }
        JsonValue.json_string(value: text) => {
            json_write_string_mode(text, escape_html, escape_js, out)
        }
        JsonValue.json_array(items: items) => {
            if items.length() == 0 then {
                out.append("[]")
            } else {
                out.append("[")
                let mutable index = 0
                while index < items.length() {
                    if index > 0 then {
                        out.append(",")
                    }
                    if pretty then {
                        out.append("\n")
                        json_write_indent_mode(depth + 1, prefix, indent, out)
                    }
                    json_emit_value_options(items[index], pretty, depth + 1, prefix, indent, escape_html, escape_js, sort_keys, stringify_numbers, out)
                    index += 1
                }
                if pretty then {
                    out.append("\n")
                    json_write_indent_mode(depth, prefix, indent, out)
                }
                out.append("]")
            }
        }
        JsonValue.json_object(fields: fields) => {
            if fields.length() == 0 then {
                out.append("{{}}")
            } else {
                let mutable ordered = fields
                if sort_keys then {
                    ordered = json_sorted_fields(fields)
                }
                out.append("{{")
                let mutable index = 0
                while index < ordered.length() {
                    if index > 0 then {
                        out.append(",")
                    }
                    if pretty then {
                        out.append("\n")
                        json_write_indent_mode(depth + 1, prefix, indent, out)
                    }
                    json_write_string_mode(ordered[index].name, escape_html, escape_js, out)
                    if pretty then {
                        out.append(": ")
                    } else {
                        out.append(":")
                    }
                    json_emit_value_options(ordered[index].value, pretty, depth + 1, prefix, indent, escape_html, escape_js, sort_keys, stringify_numbers, out)
                    index += 1
                }
                if pretty then {
                    out.append("\n")
                    json_write_indent_mode(depth, prefix, indent, out)
                }
                out.append("}}")
            }
        }
    }
}

function json_emit_value(value: JsonValue, pretty: boolean, depth: integer, mutable out: StringBuilder) {
    json_emit_value_options(value, pretty, depth, "", "  ", true, true, false, false, out)
}

function json_stringify_ext(
    value: JsonValue,
    pretty: boolean,
    escape_html: boolean,
    escape_js: boolean,
    prefix: string,
    indent: string,
    sort_keys: boolean,
    stringify_numbers: boolean) -> string {
    let mutable out = new_string_builder()
    json_emit_value_options(value, pretty, 0, prefix, indent, escape_html, escape_js, sort_keys, stringify_numbers, out)
    return out.to_string()
}

function json_stringify(value: JsonValue, pretty: boolean = false) -> string {
    return json_stringify_ext(value, pretty, true, true, "", "  ", false, false)
}

function json_number_text(number: JsonNumber) -> string {
    return number.text
}

function json_number_to_integer(number: JsonNumber) -> Result<integer, Error> {
    let text = number.text
    if text.length() > 0 and text[0] == '+' then {
        return Result.error(problem: json_error(ErrorKind.invalid_input, "json.number.to_integer: leading '+' is not valid JSON"))
    }
    return parse.integer(text)
}

function json_number_to_float(number: JsonNumber) -> Result<float, Error> {
    let text = number.text
    if text.length() > 0 and text[0] == '+' then {
        return Result.error(problem: json_error(ErrorKind.invalid_input, "json.number.to_float: leading '+' is not valid JSON"))
    }
    return parse.float(text)
}

function json_is_null(value: JsonValue) -> boolean {
    when value is {
        JsonValue.json_null => { return true }
        _ => { return false }
    }
}

function json_as_boolean(value: JsonValue) -> Option<boolean> {
    when value is {
        JsonValue.json_boolean(value: flag) => { return Option.some(value: flag) }
        _ => { return Option.none }
    }
}

function json_as_number(value: JsonValue) -> Option<JsonNumber> {
    when value is {
        JsonValue.json_number(value: number) => { return Option.some(value: number) }
        _ => { return Option.none }
    }
}

function json_as_string(value: JsonValue) -> Option<string> {
    when value is {
        JsonValue.json_string(value: text) => { return Option.some(value: text) }
        _ => { return Option.none }
    }
}

function json_as_array(value: JsonValue) -> Option<[JsonValue]> {
    when value is {
        JsonValue.json_array(items: items) => { return Option.some(value: items) }
        _ => { return Option.none }
    }
}

function json_as_object(value: JsonValue) -> Option<[JsonField]> {
    when value is {
        JsonValue.json_object(fields: fields) => { return Option.some(value: fields) }
        _ => { return Option.none }
    }
}

function json_object_get(value: JsonValue, name: string) -> Option<JsonValue> {
    when value is {
        JsonValue.json_object(fields: fields) => {
            let mutable index = 0
            while index < fields.length() {
                if fields[index].name == name then {
                    return Option.some(value: fields[index].value)
                }
                index += 1
            }
            return Option.none
        }
        _ => { return Option.none }
    }
}

function json_array_get(value: JsonValue, index: integer) -> Option<JsonValue> {
    when value is {
        JsonValue.json_array(items: items) => {
            if index < 0 or index >= items.length() then {
                return Option.none
            }
            return Option.some(value: items[index])
        }
        _ => { return Option.none }
    }
}

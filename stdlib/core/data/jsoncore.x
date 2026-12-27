// X standard library: Go encoding/json error and option types (module jsoncore)
//
// Implements the error model and helper functionality of Go's encoding/json
// and encoding/json/v2: SyntaxError/UnmarshalTypeError/InvalidUTF8Error/
// InvalidUnmarshalError/MarshalerError/UnsupportedTypeError/
// UnsupportedValueError/SemanticError records and their Error/Unwrap
// operations, plus escaping helpers (HTMLEscape, EscapeForHTML, EscapeForJS)
// and numeric quote/unquote helpers.

module jsoncore

import bytes
import errors
import floattext
import parse
import strings

record JsonSyntaxErrorInfo {
    offset: integer,
    message: string,
}

record JsonUnmarshalTypeErrorInfo {
    value: string,
    type_name: string,
    offset: integer,
    struct_name: string,
    field: string,
    err: string,
}

record JsonInvalidUTF8ErrorInfo {
    s: string,
}

record JsonInvalidUnmarshalErrorInfo {
    type_name: string,
}

record JsonMarshalerErrorInfo {
    type_name: string,
    error_text: string,
}

record JsonUnsupportedTypeErrorInfo {
    type_name: string,
}

record JsonUnsupportedValueErrorInfo {
    str: string,
    value: string,
}

record JsonSemanticErrorInfo {
    byte_offset: integer,
    json_pointer: string,
    json_kind: string,
    json_value: string,
    go_type: string,
    error_text: string,
}

function jsoncore_syntax_error_string(e: JsonSyntaxErrorInfo) -> string {
    return "invalid character " + e.message + " at offset " + string(e.offset)
}

function jsoncore_unmarshal_type_error_string(e: JsonUnmarshalTypeErrorInfo) -> string {
    let mutable out = "json: cannot unmarshal " + e.value + " into Go value of type " + e.type_name
    if e.struct_name.length() > 0 then {
        out = out + " (struct " + e.struct_name
        if e.field.length() > 0 then { out = out + "." + e.field }
        out = out + ")"
    }
    return out
}

function jsoncore_invalid_utf8_error_string(e: JsonInvalidUTF8ErrorInfo) -> string {
    return "json: invalid UTF-8 in string: " + e.s
}

function jsoncore_invalid_unmarshal_error_string(e: JsonInvalidUnmarshalErrorInfo) -> string {
    return "json: Unmarshal(non-pointer " + e.type_name + ")"
}

function jsoncore_marshaler_error_string(e: JsonMarshalerErrorInfo) -> string {
    return "json: error calling MarshalJSON for type " + e.type_name + ": " + e.error_text
}

function jsoncore_unsupported_type_error_string(e: JsonUnsupportedTypeErrorInfo) -> string {
    return "json: unsupported type: " + e.type_name
}

function jsoncore_unsupported_value_error_string(e: JsonUnsupportedValueErrorInfo) -> string {
    return "json: unsupported value: " + e.str + " (" + e.value + ")"
}

function jsoncore_semantic_error_string(e: JsonSemanticErrorInfo) -> string {
    return "json: semantic error at " + string(e.byte_offset) + " (" + e.json_pointer + "): " + e.error_text
}

function jsoncore_escape_for_html(text: string) -> string {
    let mutable out = new_string_builder()
    let mutable i = 0
    while i < text.length() {
        let ch = text[i]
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

function jsoncore_escape_for_js(text: string) -> string {
    let mutable out = new_string_builder()
    let mutable i = 0
    while i < text.length() {
        let ch = text[i]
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
        } else if ch == '<' then {
            out.append("\\u003c")
        } else if ch == '>' then {
            out.append("\\u003e")
        } else if ch == '&' then {
            out.append("\\u0026")
        } else if (ch as integer) < 32 then {
            out.append("\\u00")
            let hex = "0123456789abcdef"
            out.append_char(hex[((ch as integer) >> 4) & 15])
            out.append_char(hex[(ch as integer) & 15])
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

function jsoncore_quote(text: string) -> string {
    let mutable out = new_string_builder()
    out.append_char('"')
    let mutable i = 0
    while i < text.length() {
        let ch = text[i]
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
        } else if code < 32 then {
            out.append("\\u00")
            let hex = "0123456789abcdef"
            out.append_char(hex[(code >> 4) & 15])
            out.append_char(hex[code & 15])
        } else if code == 8232 then {
            out.append("\\u2028")
        } else if code == 8233 then {
            out.append("\\u2029")
        } else {
            out.append_char(ch)
        }
        i += 1
    }
    out.append_char('"')
    return out.to_string()
}

function jsoncore_unquote(text: string) -> Result<string, Error> {
    if text.length() < 2 or text[0] != '"' or text[text.length() - 1] != '"' then {
        return Result.error(problem: errors.new(kind: ErrorKind.invalid_input, message: "json: invalid quoted string"))
    }
    let mutable out = new_string_builder()
    let mutable i = 1
    while i < text.length() - 1 {
        let ch = text[i]
        if ch == '\\' then {
            if i + 1 >= text.length() - 1 then {
                return Result.error(problem: errors.new(kind: ErrorKind.invalid_input, message: "json: invalid escape"))
            }
            i += 1
            let esc = text[i]
            if esc == 'n' then {
                out.append_char('\n')
            } else if esc == 't' then {
                out.append_char('\t')
            } else if esc == 'r' then {
                out.append_char('\r')
            } else if esc == 'b' then {
                out.append_char(8 as character)
            } else if esc == 'f' then {
                out.append_char(12 as character)
            } else if esc == '\\' then {
                out.append_char('\\')
            } else if esc == '"' then {
                out.append_char('"')
            } else if esc == '/' then {
                out.append_char('/')
            } else if esc == 'u' then {
                if i + 4 >= text.length() - 1 then {
                    return Result.error(problem: errors.new(kind: ErrorKind.invalid_input, message: "json: invalid \\u escape"))
                }
                let mutable code = 0
                let mutable k = 0
                while k < 4 {
                    let h = text[i + 1 + k]
                    let mutable digit = -1
                    if h >= '0' and h <= '9' then {
                        digit = (h as integer) - 48
                    } else if h >= 'a' and h <= 'f' then {
                        digit = (h as integer) - 87
                    } else if h >= 'A' and h <= 'F' then {
                        digit = (h as integer) - 55
                    }
                    if digit < 0 then {
                        return Result.error(problem: errors.new(kind: ErrorKind.invalid_input, message: "json: invalid \\u escape"))
                    }
                    code = code * 16 + digit
                    k += 1
                }
                out.append_char(code as character)
                i += 4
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

function jsoncore_append_quote(data: Bytes, text: string) -> Bytes {
    let quoted = jsoncore_quote(text)
    let mutable i = 0
    while i < quoted.length() {
        bytes.append(data, quoted[i] as integer)
        i += 1
    }
    return data
}

function jsoncore_append_unquote(data: Bytes, text: string) -> Result<string, Error> {
    when jsoncore_unquote(text) is {
        Result.ok(value: decoded) => {
            bytes.append_string(data, decoded)
            return Result.ok(value: decoded)
        }
        Result.error(problem: e) => { return Result.error(problem: e) }
    }
}

function jsoncore_append_format(data: Bytes, text: string) -> Bytes {
    bytes.append_string(data, text)
    return data
}

function jsoncore_append_float(data: Bytes, value: float) -> Bytes {
    let text = jsoncore_marshal_float(value)
    return jsoncore_append_format(data, text)
}

function jsoncore_marshal_bool(value: boolean) -> string {
    if value then { return "true" }
    return "false"
}

function jsoncore_marshal_int(value: integer) -> string {
    return string(value)
}

// Returns the shortest scientific form (d.dddde±XX) that parses back to the
// same binary64 magnitude.  Uses exact floattext formatting/parsing so the
// result matches Go's strconv shortest round-trip precision.
function jsoncore_shortest_scientific(magnitude: float) -> string {
    let mutable digits = 1
    let mutable text = floattext.scientific(magnitude, digits - 1)
    while digits < 17 {
        let (status, parsed) = floattext.parse(text)
        if status == 0 and parsed == magnitude then { break }
        digits += 1
        text = floattext.scientific(magnitude, digits - 1)
    }
    return text
}

// Builds the fixed-point decimal text for a shortest scientific mantissa
// (d.dddde<exp>) by inserting the decimal point or padding with zeros.
// Using the shortest digits instead of exact binary expansion matters for
// integers at or above 2^53 (e.g. 2^63 formats as 9223372036854776000).
function jsoncore_fixed_from_scientific(mantissa: string, exponent_value: integer, negative: boolean) -> string {
    let mutable digits = new_string_builder()
    let mutable index = 0
    while index < mantissa.length() {
        if mantissa[index] != '.' then { digits.append_char(mantissa[index]) }
        index += 1
    }
    let digit_text = digits.to_string()
    let point_position = exponent_value + 1
    let mutable out = ""
    if negative then { out = "-" }
    if point_position <= 0 then {
        out = out + "0."
        let mutable zeros = 0
        while zeros < -point_position {
            out = out + "0"
            zeros += 1
        }
        return out + digit_text
    }
    if point_position >= digit_text.length() then {
        out = out + digit_text
        let mutable zeros = digit_text.length()
        while zeros < point_position {
            out = out + "0"
            zeros += 1
        }
        return out
    }
    return out + digit_text[from 0 until point_position] + "." + digit_text[from point_position until digit_text.length()]
}

function jsoncore_marshal_float(value: float) -> string {
    let (kind, negative, mantissa_bits, exponent_bits) = floattext.decompose(value)
    if kind == 3 then { return "nan" }
    if kind == 2 then {
        if negative then { return "-inf" }
        return "inf"
    }
    if kind == 1 then {
        return floattext.fixed(value, 0)
    }
    let magnitude = abs(value)
    let scientific = jsoncore_shortest_scientific(magnitude)
    when strings.cut_last(scientific, "e") is {
        Option.some(value: parts) => {
            let (mantissa, exponent_text) = parts
            when parse.parse_integer(exponent_text, 10) is {
                Result.ok(value: exponent_value) => {
                    if magnitude < 1e-6 or magnitude >= 1e21 then {
                        let mutable out = ""
                        if negative then { out = "-" }
                        out = out + mantissa + "e"
                        if exponent_value < 0 then {
                            out = out + "-" + string(-exponent_value)
                        } else {
                            out = out + "+" + string(exponent_value)
                        }
                        return out
                    }
                    return jsoncore_fixed_from_scientific(mantissa, exponent_value, negative)
                }
                Result.error(problem: e) => { return scientific }
            }
            return scientific
        }
        Option.none => { return scientific }
    }
    return scientific
}

function jsoncore_marshal_string(value: string) -> string {
    return jsoncore_quote(value)
}

function jsoncore_marshaler_error_unwrap(e: JsonMarshalerErrorInfo) -> Error {
    return errors.new(kind: ErrorKind.invalid_data, message: e.error_text)
}

function jsoncore_semantic_error_unwrap(e: JsonSemanticErrorInfo) -> Error {
    return errors.new(kind: ErrorKind.invalid_data, message: e.error_text)
}

function jsoncore_unmarshal_type_error_unwrap(e: JsonUnmarshalTypeErrorInfo) -> Error {
    return errors.new(kind: ErrorKind.invalid_data, message: e.err)
}

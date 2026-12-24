// X standard library compatibility layer: Zig ZON serializer helpers (module zigzonapi)
//
// Genuine ZON syntax fragment builders: identifier validation, quoted string
// escaping, integer/float formatting, tuple/struct containers and field
// prefixes.

module zigzonapi

import strings
import format
import fmtx
import utf8

function zigzonapi_ident(text: string) -> string {
    if text.length() == 0 then { return zigzonapi_string(text) }
    let mutable i = 0
    let mutable valid = true
    while i < text.length() {
        let ch = text[i]
        let is_letter = (ch >= 'a' and ch <= 'z') or (ch >= 'A' and ch <= 'Z') or ch == '_'
        let is_digit = ch >= '0' and ch <= '9'
        if i == 0 then {
            if not is_letter then { valid = false }
        } else {
            if not (is_letter or is_digit) then { valid = false }
        }
        i = i + 1
    }
    if valid then { return text }
    return zigzonapi_string(text)
}

function zigzonapi_string(text: string) -> string {
    let mutable out = strings_replace(text, "\\", "\\\\")
    out = strings_replace(out, "\"", "\\\"")
    out = strings_replace(out, "\n", "\\n")
    out = strings_replace(out, "\r", "\\r")
    out = strings_replace(out, "\t", "\\t")
    out = strings_replace(out, "{{", "\\{{")
    out = strings_replace(out, "}}", "\\}}")
    return "\"" + out + "\""
}

function zigzonapi_int(value: integer) -> string {
    return format_integer(value)
}

function zigzonapi_float(value: float) -> string {
    return fmtx_display_float(value)
}

function zigzonapi_code_point(code: integer) -> string {
    if code < 0 or code > 1114111 then { return zigzonapi_string("") }
    return "\'" + utf8_encode_scalar(code as character) + "\'"
}

function zigzonapi_tuple(items: [string]) -> string {
    return ".{{ " + strings_join(items, ", ") + " }}"
}

function zigzonapi_struct(fields: [string]) -> string {
    return ".{{ " + strings_join(fields, ", ") + " }}"
}

function zigzonapi_struct_open() -> string {
    return ".{{"
}

function zigzonapi_tuple_open() -> string {
    return ".{{"
}

function zigzonapi_close_container() -> string {
    return "}}"
}

function zigzonapi_field_prefix(name: string) -> string {
    return zigzonapi_ident(name) + " = "
}

function zigzonapi_field(name: string, value: string) -> string {
    return zigzonapi_field_prefix(name) + value
}

function zigzonapi_multiline_string(text: string) -> string {
    let lines = strings_split(text, "\n")
    let mutable out = "\\\\"
    let mutable i = 0
    while i < lines.length() {
        if i > 0 then { out = out + "\n\\\\" }
        out = out + lines[i]
        i = i + 1
    }
    return out
}

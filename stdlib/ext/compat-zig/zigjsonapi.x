// X standard library compatibility layer: Zig JSON diagnostics helpers (module zigjsonapi)
//
// Line/column/offset diagnostics and small JSON emission helpers built on
// X's existing json module.

module zigjsonapi

import json
import jsoncore
import strings
import bytes

function zigjsonapi_line_at(text: string, offset: integer) -> integer {
    let mutable line = 1
    let mutable i = 0
    let limit = offset
    if limit < 0 then { return 1 }
    while i < text.length() and i < limit {
        if text[i] == '\n' then { line = line + 1 }
        i = i + 1
    }
    return line
}

function zigjsonapi_column_at(text: string, offset: integer) -> integer {
    let mutable line_start = 0
    let mutable i = 0
    let limit = offset
    if limit < 0 then { return 1 }
    while i < text.length() and i < limit {
        if text[i] == '\n' then { line_start = i + 1 }
        i = i + 1
    }
    return limit - line_start + 1
}

function zigjsonapi_byte_offset(text: string, line: integer, column: integer) -> integer {
    if line <= 1 then {
        if column <= 1 then { return 0 }
        let candidate = column - 1
        if candidate > text.length() then { return text.length() }
        return candidate
    }
    let mutable current_line = 1
    let mutable i = 0
    while i < text.length() and current_line < line {
        if text[i] == '\n' then { current_line = current_line + 1 }
        i = i + 1
    }
    let mutable column_index = 1
    while i < text.length() and column_index < column {
        i = i + 1
        column_index = column_index + 1
    }
    return i
}

function zigjsonapi_quote(text: string) -> string {
    return jsoncore_quote(text)
}

function zigjsonapi_object_field(name: string, value: string) -> string {
    let mutable field = "null"
    let emitted = json_stringify(value)
    when emitted is {
        Result.ok(value: rendered) => { field = rendered }
        Result.error(problem: problem) => { field = "null" }
    }
    return jsoncore_quote(name) + ":" + field
}

function zigjsonapi_begin_object() -> string { return "{{" }
function zigjsonapi_end_object() -> string { return "}}" }
function zigjsonapi_begin_array() -> string { return "[" }
function zigjsonapi_end_array() -> string { return "]" }

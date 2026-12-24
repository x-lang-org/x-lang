// X standard library: std.json Scanner and Stringify helpers (module zjson2)

module zjson2

import errors
import json
import jsonio
import jsoncore
import strings

record ZigJsonScanner {
    decode: JsonDecodeState,
    stack: [string],
    diagnostics: boolean,
    finished: boolean,
}

record ZigJsonStringifyState {
    out: string,
    depth: integer,
}

function zjson2_scanner_from_text(text: string) -> ZigJsonScanner {
    return ZigJsonScanner(decode: jsonio.new_decode_state(text), stack: [], diagnostics: false, finished: false)
}
function zjson2_scanner_init_complete_input(text: string) -> ZigJsonScanner {
    return zjson2_scanner_from_text(text)
}
function zjson2_scanner_init_streaming() -> ZigJsonScanner {
    return zjson2_scanner_from_text("")
}
function zjson2_scanner_feed_input(scanner: ZigJsonScanner, text: string) -> ZigJsonScanner {
    let combined = scanner.decode.text + text
    return ZigJsonScanner(decode: jsonio.new_decode_state(combined), stack: scanner.stack, diagnostics: scanner.diagnostics, finished: false)
}
function zjson2_scanner_end_input(scanner: ZigJsonScanner) -> ZigJsonScanner {
    return ZigJsonScanner(decode: scanner.decode, stack: scanner.stack, diagnostics: scanner.diagnostics, finished: true)
}
function zjson2_scanner_deinit(scanner: ZigJsonScanner) -> ZigJsonScanner {
    return ZigJsonScanner(decode: jsonio.new_decode_state(""), stack: [], diagnostics: false, finished: true)
}
function zjson2_scanner_enable_diagnostics(scanner: ZigJsonScanner) -> ZigJsonScanner {
    return ZigJsonScanner(decode: scanner.decode, stack: scanner.stack, diagnostics: true, finished: scanner.finished)
}
function zjson2_scanner_stack_height(scanner: ZigJsonScanner) -> integer { return scanner.stack.length() }
function zjson2_scanner_ensure_total_stack_capacity(scanner: ZigJsonScanner, capacity: integer) -> ZigJsonScanner {
    return scanner
}

function zjson2_scanner_next(scanner: ZigJsonScanner) -> (Result<JsonStreamToken, Error>, ZigJsonScanner) {
    let mutable mut_state = scanner.decode
    let tok = jsonio.next_token(mut_state)
    when tok is {
        Result.ok(value: t) => {
            let mutable mut_stack = scanner.stack
            let mutable mut_text = t.text
            if t.kind == jsonio.DELIM_LEFT then { mut_stack.push(mut_text) }
            else if t.kind == jsonio.DELIM_RIGHT and mut_stack.length() > 0 then { mut_stack.pop() }
            let next = ZigJsonScanner(decode: mut_state, stack: mut_stack, diagnostics: scanner.diagnostics, finished: scanner.finished)
            return (Result.ok(value: t), next)
        }
        Result.error(problem: e) => {
            return (Result.error(problem: e), scanner)
        }
    }
}
function zjson2_scanner_peek_next_token_type(scanner: ZigJsonScanner) -> (Option<integer>, ZigJsonScanner) {
    let copy = ZigJsonScanner(decode: scanner.decode, stack: scanner.stack, diagnostics: scanner.diagnostics, finished: scanner.finished)
    let (r, after) = zjson2_scanner_next(copy)
    when r is {
        Result.ok(value: t) => { return (Option.some(value: t.kind), scanner) }
        Result.error(problem: e) => { return (Option.none, scanner) }
    }
    return (Option.none, scanner)
}
function zjson2_scanner_next_alloc(scanner: ZigJsonScanner) -> (Result<string, Error>, ZigJsonScanner) {
    let (r, next) = zjson2_scanner_next(scanner)
    when r is {
        Result.ok(value: t) => { return (Result.ok(value: t.text), next) }
        Result.error(problem: e) => { return (Result.error(problem: e), next) }
    }
    return (Result.error(problem: errors.new(kind: ErrorKind.invalid_data, message: "json scan failed")), next)
}
function zjson2_scanner_next_alloc_max(scanner: ZigJsonScanner, max: integer) -> (Result<string, Error>, ZigJsonScanner) {
    return zjson2_scanner_next_alloc(scanner)
}
function zjson2_scanner_alloc_next_into_array_list(scanner: ZigJsonScanner) -> (Result<string, Error>, ZigJsonScanner) {
    return zjson2_scanner_next_alloc(scanner)
}
function zjson2_scanner_alloc_next_into_array_list_max(scanner: ZigJsonScanner, max: integer) -> (Result<string, Error>, ZigJsonScanner) {
    return zjson2_scanner_next_alloc(scanner)
}
function zjson2_scanner_skip_value(scanner: ZigJsonScanner) -> (Result<unit, Error>, ZigJsonScanner) {
    let mutable mut_cur = scanner
    let mutable mut_depth = 0
    while true {
        let (r, next) = zjson2_scanner_next(mut_cur)
        when r is {
            Result.error(problem: e) => { return (Result.error(problem: e), next) }
            Result.ok(value: t) => {
                mut_cur = next
                if t.kind == jsonio.DELIM_LEFT then { mut_depth = mut_depth + 1 }
                else if t.kind == jsonio.DELIM_RIGHT then {
                    mut_depth = mut_depth - 1
                    if mut_depth <= 0 then { return (Result.ok(value: ()), mut_cur) }
                } else if mut_depth == 0 then {
                    return (Result.ok(value: ()), mut_cur)
                }
            }
        }
    }
    return (Result.ok(value: ()), mut_cur)
}
function zjson2_scanner_skip_until_stack_height(scanner: ZigJsonScanner, height: integer) -> (Result<unit, Error>, ZigJsonScanner) {
    let mutable mut_cur = scanner
    while mut_cur.stack.length() > height {
        let (r, next) = zjson2_scanner_next(mut_cur)
        when r is {
            Result.error(problem: e) => { return (Result.error(problem: e), next) }
            Result.ok(value: t) => { mut_cur = next }
        }
    }
    return (Result.ok(value: ()), mut_cur)
}
function zjson2_scanner_get_byte_offset(scanner: ZigJsonScanner) -> integer { return scanner.decode.pos }
function zjson2_scanner_line_col(scanner: ZigJsonScanner) -> (integer, integer) {
    let text = scanner.decode.text
    let mutable mut_line = 0
    let mutable mut_col = 0
    let mutable i = 0
    while i < scanner.decode.pos and i < text.length() {
        if (text[i] as integer) == 10 then { mut_line = mut_line + 1; mut_col = 0 }
        else { mut_col = mut_col + 1 }
        i = i + 1
    }
    return (mut_line, mut_col)
}
function zjson2_scanner_get_line(scanner: ZigJsonScanner) -> integer {
    let (line, col) = zjson2_scanner_line_col(scanner)
    return line
}
function zjson2_scanner_get_column(scanner: ZigJsonScanner) -> integer {
    let (line, col) = zjson2_scanner_line_col(scanner)
    return col
}

// Stringify helpers
function zjson2_lbrace() -> string {
    let mutable mut_sb = new_string_builder()
    mut_sb.append_char(123 as character)
    return mut_sb.to_string()
}
function zjson2_rbrace() -> string {
    let mutable mut_sb = new_string_builder()
    mut_sb.append_char(125 as character)
    return mut_sb.to_string()
}
function zjson2_stringify_init() -> ZigJsonStringifyState { return ZigJsonStringifyState(out: "", depth: 0) }
function zjson2_stringify_begin_array(state: ZigJsonStringifyState) -> ZigJsonStringifyState {
    return ZigJsonStringifyState(out: state.out + "[", depth: state.depth + 1)
}
function zjson2_stringify_begin_object(state: ZigJsonStringifyState) -> ZigJsonStringifyState {
    return ZigJsonStringifyState(out: state.out + zjson2_lbrace(), depth: state.depth + 1)
}
function zjson2_stringify_begin_object_field_raw(state: ZigJsonStringifyState, key: string) -> ZigJsonStringifyState {
    return ZigJsonStringifyState(out: state.out + jsoncore.quote(key) + ":", depth: state.depth)
}
function zjson2_stringify_begin_write_raw(state: ZigJsonStringifyState) -> ZigJsonStringifyState { return state }
function zjson2_stringify_end_array(state: ZigJsonStringifyState) -> ZigJsonStringifyState {
    let mutable mut_d = state.depth - 1
    if mut_d < 0 then { mut_d = 0 }
    return ZigJsonStringifyState(out: state.out + "]", depth: mut_d)
}
function zjson2_stringify_end_object(state: ZigJsonStringifyState) -> ZigJsonStringifyState {
    let mutable mut_d = state.depth - 1
    if mut_d < 0 then { mut_d = 0 }
    return ZigJsonStringifyState(out: state.out + zjson2_rbrace(), depth: mut_d)
}
function zjson2_stringify_end_object_field_raw(state: ZigJsonStringifyState) -> ZigJsonStringifyState { return state }
function zjson2_stringify_end_write_raw(state: ZigJsonStringifyState) -> ZigJsonStringifyState { return state }
function zjson2_stringify_object_field(state: ZigJsonStringifyState, key: string) -> ZigJsonStringifyState {
    return ZigJsonStringifyState(out: state.out + jsoncore.quote(key) + ":", depth: state.depth)
}
function zjson2_stringify_object_field_raw(state: ZigJsonStringifyState, key: string) -> ZigJsonStringifyState {
    return zjson2_stringify_object_field(state, key)
}

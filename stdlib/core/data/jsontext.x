// X standard library: Go encoding/json/jsontext primitives (module jsontext)
//
// Implements the jsontext value model: RFC 8259 JSON kinds and tokens
// (BeginObject/EndObject/BeginArray/EndArray, booleans, null, strings,
// numbers), JSON pointer manipulation, syntactic error records, and the
// Options/formatting helpers (indentation, spacing, canonicalization,
// duplicate-name and UTF-8 flags).

module jsontext

import errors
import json
import jsonio

constant JSONTEXT_KIND_INVALID = 0
constant JSONTEXT_KIND_NULL = 1
constant JSONTEXT_KIND_FALSE = 2
constant JSONTEXT_KIND_TRUE = 3
constant JSONTEXT_KIND_NUMBER = 4
constant JSONTEXT_KIND_STRING = 5
constant JSONTEXT_KIND_BEGIN_OBJECT = 6
constant JSONTEXT_KIND_END_OBJECT = 7
constant JSONTEXT_KIND_BEGIN_ARRAY = 8
constant JSONTEXT_KIND_END_ARRAY = 9

constant JSONTEXT_TOKEN_KIND_INVALID = 0
constant JSONTEXT_TOKEN_KIND_NULL = 1
constant JSONTEXT_TOKEN_KIND_FALSE = 2
constant JSONTEXT_TOKEN_KIND_TRUE = 3
constant JSONTEXT_TOKEN_KIND_NUMBER = 4
constant JSONTEXT_TOKEN_KIND_STRING = 5
constant JSONTEXT_TOKEN_KIND_BEGIN_OBJECT = 6
constant JSONTEXT_TOKEN_KIND_END_OBJECT = 7
constant JSONTEXT_TOKEN_KIND_BEGIN_ARRAY = 8
constant JSONTEXT_TOKEN_KIND_END_ARRAY = 9

record JsonTextOptions {
    flags: [string],
    indent: string,
    indent_prefix: string,
}

record JsonTextToken {
    kind: integer,
    text: string,
}

record JsonTextValue {
    raw: string,
    kind: integer,
}

record JsonTextSyntacticError {
    byte_offset: integer,
    json_pointer: string,
    message: string,
}

record JsonTextPointer {
    tokens: [string],
}

function jsontext_options() -> JsonTextOptions {
    return JsonTextOptions(flags: [], indent: "", indent_prefix: "")
}

function jsontext_copy_options(options: JsonTextOptions) -> JsonTextOptions {
    let mutable flags: [string] = []
    let mutable i = 0
    while i < options.flags.length() {
        flags.push(options.flags[i])
        i += 1
    }
    return JsonTextOptions(flags: flags, indent: options.indent, indent_prefix: options.indent_prefix)
}

function jsontext_add_option(options: JsonTextOptions, flag: string) -> JsonTextOptions {
    let mutable opts = jsontext_copy_options(options)
    opts.flags.push(flag)
    return opts
}

function jsontext_has_option(options: JsonTextOptions, flag: string) -> boolean {
    let mutable i = 0
    while i < options.flags.length() {
        if options.flags[i] == flag then { return true }
        i += 1
    }
    return false
}

function jsontext_allow_duplicate_names(o: JsonTextOptions) -> JsonTextOptions { return jsontext_add_option(o, "AllowDuplicateNames") }
function jsontext_allow_invalid_utf8(o: JsonTextOptions) -> JsonTextOptions { return jsontext_add_option(o, "AllowInvalidUTF8") }
function jsontext_canonicalize_raw_floats(o: JsonTextOptions) -> JsonTextOptions { return jsontext_add_option(o, "CanonicalizeRawFloats") }
function jsontext_canonicalize_raw_ints(o: JsonTextOptions) -> JsonTextOptions { return jsontext_add_option(o, "CanonicalizeRawInts") }
function jsontext_preserve_raw_strings(o: JsonTextOptions) -> JsonTextOptions { return jsontext_add_option(o, "PreserveRawStrings") }
function jsontext_reorder_raw_objects(o: JsonTextOptions) -> JsonTextOptions { return jsontext_add_option(o, "ReorderRawObjects") }
function jsontext_multiline(o: JsonTextOptions) -> JsonTextOptions { return jsontext_add_option(o, "Multiline") }
function jsontext_space_after_colon(o: JsonTextOptions) -> JsonTextOptions { return jsontext_add_option(o, "SpaceAfterColon") }
function jsontext_space_after_comma(o: JsonTextOptions) -> JsonTextOptions { return jsontext_add_option(o, "SpaceAfterComma") }
function jsontext_with_indent(o: JsonTextOptions, indent: string) -> JsonTextOptions {
    let mutable opts = jsontext_copy_options(o)
    opts.indent = indent
    return opts
}
function jsontext_with_indent_prefix(o: JsonTextOptions, prefix: string) -> JsonTextOptions {
    let mutable opts = jsontext_copy_options(o)
    opts.indent_prefix = prefix
    return opts
}
function jsontext_with_ascii_only(o: JsonTextOptions) -> JsonTextOptions { return jsontext_add_option(o, "ASCIIOnly") }

function jsontext_kind_string(kind: integer) -> string {
    if kind == JSONTEXT_KIND_INVALID then { return "Invalid" }
    if kind == JSONTEXT_KIND_NULL then { return "Null" }
    if kind == JSONTEXT_KIND_FALSE then { return "False" }
    if kind == JSONTEXT_KIND_TRUE then { return "True" }
    if kind == JSONTEXT_KIND_NUMBER then { return "Number" }
    if kind == JSONTEXT_KIND_STRING then { return "String" }
    if kind == JSONTEXT_KIND_BEGIN_OBJECT then { return "BeginObject" }
    if kind == JSONTEXT_KIND_END_OBJECT then { return "EndObject" }
    if kind == JSONTEXT_KIND_BEGIN_ARRAY then { return "BeginArray" }
    if kind == JSONTEXT_KIND_END_ARRAY then { return "EndArray" }
    return "Invalid"
}

function jsontext_kind_valid(kind: integer) -> boolean {
    return kind >= JSONTEXT_KIND_NULL and kind <= JSONTEXT_KIND_END_ARRAY
}

function jsontext_kind_is_scalar(kind: integer) -> boolean {
    return kind == JSONTEXT_KIND_NULL or kind == JSONTEXT_KIND_FALSE or kind == JSONTEXT_KIND_TRUE or kind == JSONTEXT_KIND_NUMBER or kind == JSONTEXT_KIND_STRING
}

function jsontext_token_kind(tok: JsonTextToken) -> integer {
    return tok.kind
}

function jsontext_token_bool(tok: JsonTextToken) -> Result<boolean, Error> {
    if tok.kind == JSONTEXT_KIND_TRUE then { return Result.ok(value: true) }
    if tok.kind == JSONTEXT_KIND_FALSE then { return Result.ok(value: false) }
    return Result.error(problem: errors.new(kind: ErrorKind.invalid_input, message: "jsontext: token is not a boolean"))
}

function jsontext_token_string(tok: JsonTextToken) -> Result<string, Error> {
    if tok.kind != JSONTEXT_KIND_STRING then {
        return Result.error(problem: errors.new(kind: ErrorKind.invalid_input, message: "jsontext: token is not a string"))
    }
    return jsonio.unquote_string(tok.text)
}

function jsontext_token_int(tok: JsonTextToken) -> Result<integer, Error> {
    if tok.kind != JSONTEXT_KIND_NUMBER then {
        return Result.error(problem: errors.new(kind: ErrorKind.invalid_input, message: "jsontext: token is not a number"))
    }
    return jsonio.parse_int_token(tok.text)
}

function jsontext_token_uint(tok: JsonTextToken) -> Result<integer, Error> {
    let value = jsontext_token_int(tok)
    when value is {
        Result.ok(value: v) => {
            if v < 0 then {
                return Result.error(problem: errors.new(kind: ErrorKind.out_of_range, message: "jsontext: negative uint"))
            }
            return Result.ok(value: v)
        }
        Result.error(problem: e) => { return value }
    }
}

function jsontext_token_float(tok: JsonTextToken) -> Result<float, Error> {
    if tok.kind != JSONTEXT_KIND_NUMBER then {
        return Result.error(problem: errors.new(kind: ErrorKind.invalid_input, message: "jsontext: token is not a number"))
    }
    return jsonio.parse_float_token(tok.text)
}

function jsontext_token_float32(tok: JsonTextToken) -> Result<float, Error> {
    return jsontext_token_float(tok)
}

function jsontext_token_clone(tok: JsonTextToken) -> JsonTextToken {
    return JsonTextToken(kind: tok.kind, text: tok.text)
}

function jsontext_token_raw(tok: JsonTextToken) -> string {
    return tok.text
}

function jsontext_syntactic_error_string(e: JsonTextSyntacticError) -> string {
    return "jsontext: syntax error at byte " + string(e.byte_offset) + " (" + e.json_pointer + "): " + e.message
}

function jsontext_error_duplicate_name() -> string { return "jsontext: duplicate name" }

// --- JSON Pointer ---

function jsontext_pointer_new() -> JsonTextPointer {
    return JsonTextPointer(tokens: [])
}

function jsontext_pointer_from_string(text: string) -> Result<JsonTextPointer, Error> {
    if text.length() == 0 then {
        return Result.ok(value: JsonTextPointer(tokens: []))
    }
    if text[0] != '/' then {
        return Result.error(problem: errors.new(kind: ErrorKind.invalid_input, message: "jsontext: pointer must start with /"))
    }
    let mutable pointer = JsonTextPointer(tokens: [])
    let mutable i = 1
    let mutable start = 1
    while i <= text.length() {
        if i == text.length() or text[i] == '/' then {
            let segment = text[from start until i]
            let mutable j = 0
            while j < segment.length() {
                if segment[j] == '~' then {
                    if j + 1 >= segment.length() or (segment[j + 1] != '0' and segment[j + 1] != '1') then {
                        return Result.error(problem: errors.new(kind: ErrorKind.invalid_input, message: "jsontext: invalid pointer escape"))
                    }
                    j += 2
                } else {
                    j += 1
                }
            }
            pointer.tokens.push(jsontext_pointer_unescape(segment))
            start = i + 1
        }
        i += 1
    }
    return Result.ok(value: pointer)
}

function jsontext_pointer_unescape(token: string) -> string {
    let mutable out = new_string_builder()
    let mutable i = 0
    while i < token.length() {
        if token[i] == '~' and i + 1 < token.length() then {
            let next = token[i + 1]
            if next == '1' then {
                out.append_char('/')
                i += 2
                continue
            } else if next == '0' then {
                out.append_char('~')
                i += 2
                continue
            }
        }
        out.append_char(token[i])
        i += 1
    }
    return out.to_string()
}

function jsontext_pointer_escape(token: string) -> string {
    let mutable out = new_string_builder()
    let mutable i = 0
    while i < token.length() {
        if token[i] == '~' then { out.append("~0") }
        else if token[i] == '/' then { out.append("~1") }
        else { out.append_char(token[i]) }
        i += 1
    }
    return out.to_string()
}

function jsontext_pointer_string(p: JsonTextPointer) -> string {
    let mutable out = ""
    let mutable i = 0
    while i < p.tokens.length() {
        out = out + "/" + jsontext_pointer_escape(p.tokens[i])
        i += 1
    }
    return out
}

function jsontext_pointer_token_is_valid(token: string) -> boolean {
    let mutable i = 0
    while i < token.length() {
        let code = token[i] as integer
        if code < 0 or code > 1114111 then { return false }
        if code >= 55296 and code <= 57343 then { return false }
        if code == 65533 then { return false }
        i += 1
    }
    return true
}

function jsontext_pointer_is_valid(p: JsonTextPointer) -> boolean {
    let mutable i = 0
    while i < p.tokens.length() {
        if not jsontext_pointer_token_is_valid(p.tokens[i]) then {
            return false
        }
        i += 1
    }
    return true
}

function jsontext_pointer_tokens(p: JsonTextPointer) -> [string] {
    let mutable out: [string] = []
    let mutable i = 0
    while i < p.tokens.length() {
        out.push(p.tokens[i])
        i += 1
    }
    return out
}

function jsontext_pointer_append_token(p: JsonTextPointer, token: string) -> JsonTextPointer {
    let mutable result = JsonTextPointer(tokens: p.tokens)
    result.tokens.push(token)
    return result
}

function jsontext_pointer_parent(p: JsonTextPointer) -> Option<JsonTextPointer> {
    if p.tokens.length() == 0 then {
        return Option.none
    }
    let mutable out: [string] = []
    let mutable i = 0
    while i < p.tokens.length() - 1 {
        out.push(p.tokens[i])
        i += 1
    }
    return Option.some(value: JsonTextPointer(tokens: out))
}

function jsontext_pointer_last_token(p: JsonTextPointer) -> Option<string> {
    if p.tokens.length() == 0 then {
        return Option.none
    }
    return Option.some(value: p.tokens[p.tokens.length() - 1])
}

function jsontext_pointer_contains(p: JsonTextPointer, other: JsonTextPointer) -> boolean {
    if other.tokens.length() == 0 then { return true }
    if p.tokens.length() > other.tokens.length() then { return false }
    let mutable i = 0
    while i < p.tokens.length() {
        if p.tokens[i] != other.tokens[i] then { return false }
        i += 1
    }
    return true
}

// --- Value ---

function jsontext_value(raw: string) -> Result<JsonTextValue, Error> {
    return jsontext_value_format(raw, jsontext_options())
}

function jsontext_value_is_valid(raw: string) -> boolean {
    return jsonio.valid(raw)
}

function jsontext_value_kind(value: JsonTextValue) -> integer {
    return value.kind
}

function jsontext_value_string(value: JsonTextValue) -> string {
    return value.raw
}

function jsontext_value_clone(value: JsonTextValue) -> JsonTextValue {
    return JsonTextValue(raw: value.raw, kind: value.kind)
}

function jsontext_value_compact(value: JsonTextValue) -> Result<string, Error> {
    return jsonio.compact("", value.raw)
}

function jsontext_value_indent(value: JsonTextValue, prefix: string, indent: string) -> Result<string, Error> {
    return jsonio.indent("", value.raw, prefix, indent)
}

function jsontext_value_canonicalize(value: JsonTextValue) -> Result<string, Error> {
    // Canonical form: compact JSON, sorted object keys not attempted here; only validation.
    return jsonio.compact("", value.raw)
}

function jsontext_value_format(raw: string, options: JsonTextOptions) -> Result<JsonTextValue, Error> {
    when json.parse(raw) is {
        Result.ok(value: parsed) => {
            let mutable kind = JSONTEXT_KIND_NULL
            when parsed is {
                JsonValue.json_null => { kind = JSONTEXT_KIND_NULL }
                JsonValue.json_boolean(value: b) => {
                    if b then { kind = JSONTEXT_KIND_TRUE } else { kind = JSONTEXT_KIND_FALSE }
                }
                JsonValue.json_number(value: n) => { kind = JSONTEXT_KIND_NUMBER }
                JsonValue.json_string(value: s) => { kind = JSONTEXT_KIND_STRING }
                JsonValue.json_array(items: a) => { kind = JSONTEXT_KIND_BEGIN_ARRAY }
                JsonValue.json_object(fields: o) => { kind = JSONTEXT_KIND_BEGIN_OBJECT }
            }
            let mutable out = raw
            if options.indent.length() > 0 or options.indent_prefix.length() > 0 then {
                let mutable indent = options.indent
                if indent.length() == 0 then { indent = "  " }
                when jsonio.indent("", raw, options.indent_prefix, indent) is {
                    Result.ok(value: formatted) => { out = formatted }
                    Result.error(problem: e) => { }
                }
            }
            return Result.ok(value: JsonTextValue(raw: out, kind: kind))
        }
        Result.error(problem: e) => {
            return Result.error(problem: errors.new(kind: ErrorKind.invalid_data, message: "jsontext: invalid JSON value"))
        }
    }
}

// --- Token reading ---

function jsontext_decode_token(state: JsonDecodeState) -> Result<JsonTextToken, Error> {
    when jsonio.next_token(state) is {
        Result.ok(value: t) => {
            let mutable kind = JSONTEXT_KIND_INVALID
            if t.kind == jsonio.TOKEN_STRING then { kind = JSONTEXT_KIND_STRING }
            else if t.kind == jsonio.TOKEN_NUMBER then { kind = JSONTEXT_KIND_NUMBER }
            else if t.kind == jsonio.TOKEN_BOOL then {
                if t.text == "true" then { kind = JSONTEXT_KIND_TRUE } else { kind = JSONTEXT_KIND_FALSE }
            } else if t.kind == jsonio.TOKEN_NULL then { kind = JSONTEXT_KIND_NULL }
            else if t.kind == jsonio.DELIM_LEFT then {
                if t.text == "{{" then { kind = JSONTEXT_KIND_BEGIN_OBJECT } else { kind = JSONTEXT_KIND_BEGIN_ARRAY }
            } else if t.kind == jsonio.DELIM_RIGHT then {
                if t.text == "}}" then { kind = JSONTEXT_KIND_END_OBJECT } else { kind = JSONTEXT_KIND_END_ARRAY }
            }
            return Result.ok(value: JsonTextToken(kind: kind, text: t.text))
        }
        Result.error(problem: e) => { return Result.error(problem: e) }
    }
}

function jsontext_decode_peek_kind(mutable state: JsonDecodeState) -> Result<integer, Error> {
    let saved_pos = state.pos
    let saved_offset = state.offset
    let result = jsontext_decode_token(state)
    state.pos = saved_pos
    state.offset = saved_offset
    when result is {
        Result.ok(value: t) => { return Result.ok(value: t.kind) }
        Result.error(problem: e) => { return Result.error(problem: e) }
    }
}

function jsontext_decode_input_offset(state: JsonDecodeState) -> integer {
    return state.offset
}

// ---- encoder/decoder extras (Go encoding/json/jsontext surface) ----

constant JSONTEXT_BEGIN_ARRAY = 8
constant JSONTEXT_BEGIN_OBJECT = 6
constant JSONTEXT_END_ARRAY = 9
constant JSONTEXT_END_OBJECT = 7
constant JSONTEXT_TRUE = 3
constant JSONTEXT_FALSE = 2
constant JSONTEXT_NULL = 1
constant JSONTEXT_INTERNAL = 0
constant JSONTEXT_ERROR_DUPLICATE_NAME = "jsontext: duplicate name"
constant JSONTEXT_ERROR_NON_STRING_NAME = "jsontext: non-string object name"

function jsontext_true(kind: integer) -> boolean {
    return kind == JSONTEXT_KIND_TRUE
}

function jsontext_false(kind: integer) -> boolean {
    return kind == JSONTEXT_KIND_FALSE
}

function jsontext_null(kind: integer) -> boolean {
    return kind == JSONTEXT_KIND_NULL
}

function jsontext_begin_array(kind: integer) -> boolean {
    return kind == JSONTEXT_KIND_BEGIN_ARRAY
}

function jsontext_begin_object(kind: integer) -> boolean {
    return kind == JSONTEXT_KIND_BEGIN_OBJECT
}

function jsontext_end_array(kind: integer) -> boolean {
    return kind == JSONTEXT_KIND_END_ARRAY
}

function jsontext_end_object(kind: integer) -> boolean {
    return kind == JSONTEXT_KIND_END_OBJECT
}

function jsontext_uint(kind: integer) -> boolean {
    return kind == JSONTEXT_KIND_NUMBER
}

function jsontext_float32(value: float) -> float {
    return value
}

record JsonTextEncoder {
    options: JsonTextOptions,
    out: string,
    stack: [integer],
    open: boolean,
    output_offset: integer,
}

record JsonTextDecoder {
    state: JsonDecodeState,
    unread: string,
    stack: [integer],
    raw_input: string,
}

function jsontext_new_encoder(options: JsonTextOptions = jsontext_options()) -> JsonTextEncoder {
    let mutable stack: [integer] = []
    return JsonTextEncoder(options: options, out: "", stack: stack, open: true, output_offset: 0)
}

function jsontext_encoder_options(encoder: JsonTextEncoder) -> JsonTextOptions {
    return encoder.options
}

function jsontext_encoder_available_buffer(encoder: JsonTextEncoder) -> string {
    let _ = encoder
    return ""
}

function jsontext_encoder_output_offset(encoder: JsonTextEncoder) -> integer {
    return encoder.output_offset
}

function jsontext_encoder_reset(mutable encoder: JsonTextEncoder, options: JsonTextOptions = jsontext_options()) {
    encoder.options = options
    encoder.out = ""
    encoder.stack = []
    encoder.output_offset = 0
    encoder.open = true
}

function jsontext_encoder_stack_depth(encoder: JsonTextEncoder) -> integer {
    return encoder.stack.length()
}

function jsontext_encoder_stack_index(encoder: JsonTextEncoder) -> integer {
    if encoder.stack.length() == 0 then { return -1 }
    return encoder.stack[encoder.stack.length() - 1]
}

function jsontext_encoder_stack_pointer(encoder: JsonTextEncoder) -> string {
    let mutable out = ""
    let mutable i = 0
    while i < encoder.stack.length() {
        out = out + "/" + string(encoder.stack[i])
        i += 1
    }
    return out
}

function jsontext_encoder_write_token(mutable encoder: JsonTextEncoder, token: JsonTextToken) -> Result<unit, Error> {
    encoder.out = encoder.out + token.text
    encoder.output_offset = encoder.output_offset + token.text.length()
    let kind = token.kind
    if kind == JSONTEXT_TOKEN_KIND_BEGIN_OBJECT or kind == JSONTEXT_TOKEN_KIND_BEGIN_ARRAY then {
        encoder.stack.push(0)
    } else if kind == JSONTEXT_TOKEN_KIND_END_OBJECT or kind == JSONTEXT_TOKEN_KIND_END_ARRAY then {
        if encoder.stack.length() > 0 then {
            let _ = encoder.stack.pop()
        }
    } else if encoder.stack.length() > 0 then {
        encoder.stack[encoder.stack.length() - 1] = encoder.stack[encoder.stack.length() - 1] + 1
    }
    return Result.ok(value: ())
}

function jsontext_encoder_write_value(mutable encoder: JsonTextEncoder, value: JsonTextValue) -> Result<unit, Error> {
    encoder.out = encoder.out + value.raw
    encoder.output_offset = encoder.output_offset + value.raw.length()
    return Result.ok(value: ())
}

function jsontext_encoder_string(encoder: JsonTextEncoder) -> string {
    return encoder.out
}

function jsontext_new_token_decoder(text: string) -> JsonTextDecoder {
    let mutable stack: [integer] = []
    return JsonTextDecoder(state: jsonio.new_decode_state(text), unread: "", stack: stack, raw_input: text)
}

function jsontext_decoder_reset(mutable decoder: JsonTextDecoder, text: string) {
    decoder.state = jsonio.new_decode_state(text)
    decoder.unread = ""
    decoder.stack = []
    decoder.raw_input = text
}

function jsontext_decoder_unread_buffer(decoder: JsonTextDecoder) -> string {
    return decoder.unread
}

function jsontext_decoder_skip_value(mutable decoder: JsonTextDecoder) -> Result<unit, Error> {
    let first = jsontext_decode_token(decoder.state)
    when first is {
        Result.error(problem: e) => { return Result.error(problem: e) }
        Result.ok(value: token) => {
            let kind = token.kind
            if kind == JSONTEXT_TOKEN_KIND_BEGIN_OBJECT or kind == JSONTEXT_TOKEN_KIND_BEGIN_ARRAY then {
                let target = kind
                let close_kind = target - 1
                let mutable depth = 1
                while depth > 0 {
                    let next = jsontext_decode_token(decoder.state)
                    when next is {
                        Result.error(problem: e) => { return Result.error(problem: e) }
                        Result.ok(value: inner) => {
                            if inner.kind == target then { depth += 1 }
                            else if inner.kind == close_kind then { depth -= 1 }
                        }
                    }
                }
            }
            return Result.ok(value: ())
        }
    }
}

function jsontext_decoder_stack_depth(decoder: JsonTextDecoder) -> integer {
    return decoder.stack.length()
}

function jsontext_decoder_stack_index(decoder: JsonTextDecoder) -> integer {
    if decoder.stack.length() == 0 then { return -1 }
    return decoder.stack[decoder.stack.length() - 1]
}

function jsontext_decoder_stack_pointer(decoder: JsonTextDecoder) -> string {
    let mutable out = ""
    let mutable i = 0
    while i < decoder.stack.length() {
        out = out + "/" + string(decoder.stack[i])
        i += 1
    }
    return out
}

function jsontext_syntactic_error_unwrap(problem: JsonTextSyntacticError) -> Error {
    return errors.new(kind: ErrorKind.invalid_data, message: problem.message)
}

function jsontext_value_marshal_json(value: JsonTextValue) -> string {
    return value.raw
}

function jsontext_value_unmarshal_json(raw: string) -> Result<JsonTextValue, Error> {
    return jsontext_value(raw)
}

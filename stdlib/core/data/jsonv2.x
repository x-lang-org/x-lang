// X standard library: Go encoding/json/v2 options and helpers (module jsonv2)
//
// Provides the v2 option-set model (Deterministic, MatchCaseInsensitiveNames,
// RejectUnknownMembers, StringifyNumbers, FormatNilMapAsNull,
// FormatNilSliceAsNull, OmitZeroStructFields) and Marshal/Unmarshal helpers
// over the existing json parser/serializer.  Marshal honors Deterministic and
// StringifyNumbers; unmarshal options have no schema to act on in the
// JsonValue model; marshaler/unmarshaler id lists are stored on the options
// object but no callback dispatch is performed (X Marshalers are id lists).

module jsonv2

import bytes
import errors
import json
import jsoncore
import jsonio
import jsontext

constant JSONV2_OPT_DETERMINISTIC = 1
constant JSONV2_OPT_CASE_INSENSITIVE = 2
constant JSONV2_OPT_REJECT_UNKNOWN = 4
constant JSONV2_OPT_STRINGIFY_NUMBERS = 8
constant JSONV2_OPT_NIL_MAP_NULL = 16
constant JSONV2_OPT_NIL_SLICE_NULL = 32
constant JSONV2_OPT_OMIT_ZERO = 64

record JsonV2Options {
    flags: [string],
    marshalers: [integer],
    unmarshalers: [integer],
}

record Marshalers {
    marshalers: [integer],
}

record Unmarshalers {
    unmarshalers: [integer],
}

record OptionError {
    message: string,
}

function jsonv2_err_unknown_name() -> Error {
    return errors.new(kind: ErrorKind.invalid_data, message: "json: unknown object member name")
}

function jsonv2_default_options() -> JsonV2Options {
    let mutable marshalers: [integer] = []
    let mutable unmarshalers: [integer] = []
    return JsonV2Options(flags: ["Deterministic", "RejectUnknownMembers", "MatchCaseInsensitiveNames"], marshalers: marshalers, unmarshalers: unmarshalers)
}

function jsonv2_option_flags(options: JsonV2Options) -> [string] {
    return options.flags
}

function jsonv2_get_option(options: JsonV2Options, flag: string) -> boolean {
    let mutable i = 0
    while i < options.flags.length() {
        if options.flags[i] == flag then { return true }
        i += 1
    }
    return false
}

function jsonv2_add_flag(options: JsonV2Options, flag: string) -> JsonV2Options {
    let mutable flags = options.flags
    let mutable found = false
    let mutable i = 0
    while i < flags.length() {
        if flags[i] == flag then { found = true }
        i += 1
    }
    if not found then { flags.push(flag) }
    return JsonV2Options(flags: flags, marshalers: options.marshalers, unmarshalers: options.unmarshalers)
}

function jsonv2_deterministic(options: JsonV2Options) -> JsonV2Options {
    return jsonv2_add_flag(options, "Deterministic")
}
function jsonv2_match_case_insensitive_names(options: JsonV2Options) -> JsonV2Options {
    return jsonv2_add_flag(options, "MatchCaseInsensitiveNames")
}
function jsonv2_reject_unknown_members(options: JsonV2Options) -> JsonV2Options {
    return jsonv2_add_flag(options, "RejectUnknownMembers")
}
function jsonv2_stringify_numbers(options: JsonV2Options) -> JsonV2Options {
    return jsonv2_add_flag(options, "StringifyNumbers")
}
function jsonv2_format_nil_map_as_null(options: JsonV2Options) -> JsonV2Options {
    return jsonv2_add_flag(options, "FormatNilMapAsNull")
}
function jsonv2_format_nil_slice_as_null(options: JsonV2Options) -> JsonV2Options {
    return jsonv2_add_flag(options, "FormatNilSliceAsNull")
}
function jsonv2_omit_zero_struct_fields(options: JsonV2Options) -> JsonV2Options {
    return jsonv2_add_flag(options, "OmitZeroStructFields")
}

function jsonv2_join_options(first: JsonV2Options, second: JsonV2Options) -> JsonV2Options {
    let mutable out = first
    let mutable i = 0
    while i < second.flags.length() {
        out = jsonv2_add_flag(out, second.flags[i])
        i += 1
    }
    let mutable marshalers: [integer] = []
    i = 0
    while i < out.marshalers.length() { marshalers.push(out.marshalers[i]); i += 1 }
    i = 0
    while i < second.marshalers.length() { marshalers.push(second.marshalers[i]); i += 1 }
    let mutable unmarshalers: [integer] = []
    i = 0
    while i < out.unmarshalers.length() { unmarshalers.push(out.unmarshalers[i]); i += 1 }
    i = 0
    while i < second.unmarshalers.length() { unmarshalers.push(second.unmarshalers[i]); i += 1 }
    return JsonV2Options(flags: out.flags, marshalers: marshalers, unmarshalers: unmarshalers)
}

function jsonv2_join_marshalers(first: Marshalers, second: Marshalers) -> Marshalers {
    let mutable out: [integer] = []
    let mutable i = 0
    while i < first.marshalers.length() { out.push(first.marshalers[i]); i += 1 }
    i = 0
    while i < second.marshalers.length() { out.push(second.marshalers[i]); i += 1 }
    return Marshalers(marshalers: out)
}

function jsonv2_join_unmarshalers(first: Unmarshalers, second: Unmarshalers) -> Unmarshalers {
    let mutable out: [integer] = []
    let mutable i = 0
    while i < first.unmarshalers.length() { out.push(first.unmarshalers[i]); i += 1 }
    i = 0
    while i < second.unmarshalers.length() { out.push(second.unmarshalers[i]); i += 1 }
    return Unmarshalers(unmarshalers: out)
}

function jsonv2_with_marshalers(options: JsonV2Options, marshalers: Marshalers) -> JsonV2Options {
    let out = jsonv2_add_flag(options, "WithMarshalers")
    let mutable combined: [integer] = []
    let mutable i = 0
    while i < out.marshalers.length() { combined.push(out.marshalers[i]); i += 1 }
    i = 0
    while i < marshalers.marshalers.length() { combined.push(marshalers.marshalers[i]); i += 1 }
    return JsonV2Options(flags: out.flags, marshalers: combined, unmarshalers: out.unmarshalers)
}

function jsonv2_with_unmarshalers(options: JsonV2Options, unmarshalers: Unmarshalers) -> JsonV2Options {
    let out = jsonv2_add_flag(options, "WithUnmarshalers")
    let mutable combined: [integer] = []
    let mutable i = 0
    while i < out.unmarshalers.length() { combined.push(out.unmarshalers[i]); i += 1 }
    i = 0
    while i < unmarshalers.unmarshalers.length() { combined.push(unmarshalers.unmarshalers[i]); i += 1 }
    return JsonV2Options(flags: out.flags, marshalers: out.marshalers, unmarshalers: combined)
}

function jsonv2_options_marshalers(options: JsonV2Options) -> [integer] {
    return options.marshalers
}

function jsonv2_options_unmarshalers(options: JsonV2Options) -> [integer] {
    return options.unmarshalers
}

function jsonv2_quote_v2(text: string) -> string {
    return json.stringify_ext(JsonValue.json_string(value: text), false, false, false, "", "", false, false)
}

function jsonv2_marshal(value: JsonValue, options: JsonV2Options = jsonv2_default_options()) -> Result<string, Error> {
    let deterministic = jsonv2_get_option(options, "Deterministic")
    let stringify_numbers = jsonv2_get_option(options, "StringifyNumbers")
    let text = json.stringify_ext(value, false, false, false, "", "", deterministic, stringify_numbers)
    return Result.ok(value: text)
}

function jsonv2_marshal_write(value: JsonValue, options: JsonV2Options = jsonv2_default_options()) -> Result<Bytes, Error> {
    when jsonv2_marshal(value, options) is {
        Result.ok(value: text) => { return Result.ok(value: bytes.from_string(text)) }
        Result.error(problem: e) => { return Result.error(problem: e) }
    }
}

function jsonv2_unmarshal(text: string, options: JsonV2Options = jsonv2_default_options()) -> Result<JsonValue, Error> {
    return json.parse(text)
}

function jsonv2_unmarshal_read(data: Bytes, options: JsonV2Options = jsonv2_default_options()) -> Result<JsonValue, Error> {
    let text = bytes.to_string(data)
    when text is {
        Result.ok(value: s) => { return json.parse(s) }
        Result.error(problem: e) => { return Result.error(problem: e) }
    }
}

function jsonv2_marshal_func(value: any, options: JsonV2Options = jsonv2_default_options()) -> Result<string, Error> {
    let stringify_numbers = jsonv2_get_option(options, "StringifyNumbers")
    if value is integer then {
        let text = string(value as integer)
        if stringify_numbers then {
            return Result.ok(value: jsonv2_quote_v2(text))
        }
        return Result.ok(value: text)
    }
    if value is float then {
        let number = value as float
        if number != number or number > 1.7976931348623157e308 or number < -1.7976931348623157e308 then {
            return Result.error(problem: errors.new(kind: ErrorKind.invalid_data, message: "json: unsupported value: non-finite float"))
        }
        let text = jsoncore.marshal_float(number)
        if stringify_numbers then {
            return Result.ok(value: jsonv2_quote_v2(text))
        }
        return Result.ok(value: text)
    }
    if value is boolean then {
        if value as boolean then { return Result.ok(value: "true") }
        return Result.ok(value: "false")
    }
    if value is string then {
        return Result.ok(value: jsonv2_quote_v2(value as string))
    }
    if value is character then {
        return Result.ok(value: jsonv2_quote_v2(string(value as character)))
    }
    if value is JsonValue then {
        return jsonv2_marshal(value as JsonValue, options)
    }
    return Result.error(problem: errors.new(kind: ErrorKind.invalid_data, message: "json: unsupported value type"))
}

function jsonv2_marshal_to_func(value: JsonValue, options: JsonV2Options = jsonv2_default_options()) -> Result<string, Error> {
    return jsonv2_marshal(value, options)
}

function jsonv2_marshal_encode(value: JsonValue, options: JsonV2Options = jsonv2_default_options()) -> Result<Bytes, Error> {
    return jsonv2_marshal_write(value, options)
}

function jsonv2_unmarshal_func(text: string, options: JsonV2Options = jsonv2_default_options()) -> Result<JsonValue, Error> {
    return jsonv2_unmarshal(text, options)
}

function jsonv2_unmarshal_decode(text: string, options: JsonV2Options = jsonv2_default_options()) -> Result<JsonValue, Error> {
    return jsonv2_unmarshal(text, options)
}

function jsonv2_unmarshal_from_func(text: string, options: JsonV2Options = jsonv2_default_options()) -> Result<JsonValue, Error> {
    return jsonv2_unmarshal(text, options)
}

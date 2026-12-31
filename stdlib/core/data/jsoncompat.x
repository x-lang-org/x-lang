// X standard library: Go encoding/json v1 compatibility options (module jsoncompat)
//
// Implements the option/helper surface added for legacy semantics: decoder
// flags (DisallowUnknownFields, UseNumber), encoder options (SetEscapeHTML,
// SetIndent), RawMessage, and typed conversion helpers used by json/v2's
// legacy bridge.  Decoding/encoding delegates to the existing json, jsonio and
// json modules.  Encoder escape/indent options are applied by encoder_encode;
// decoder flags are stored on the decoder but the schema-less JsonValue path
// has no struct fields to reject and numbers already keep their raw text.

module jsoncompat

import bytes
import errors
import json
import jsoncore
import jsonio
import jsontext

constant JSONCOMPAT_OPTIONS_ESCAPE_HTML = 1
constant JSONCOMPAT_OPTIONS_DISALLOW_UNKNOWN = 2
constant JSONCOMPAT_OPTIONS_USE_NUMBER = 4
constant JSONCOMPAT_OPTIONS_FORMAT_BYTE_ARRAY = 8
constant JSONCOMPAT_OPTIONS_FORMAT_BYTES_LEGACY = 16
constant JSONCOMPAT_OPTIONS_FORMAT_DURATION_NANO = 32
constant JSONCOMPAT_OPTIONS_STRINGIFY = 64
constant JSONCOMPAT_OPTIONS_MERGE_LEGACY = 128
constant JSONCOMPAT_OPTIONS_OMIT_EMPTY_LEGACY = 256
constant JSONCOMPAT_OPTIONS_REPORT_ERRORS_LEGACY = 512
constant JSONCOMPAT_OPTIONS_UNMARSHAL_ARRAY_ANY_LENGTH = 1024
constant JSONCOMPAT_OPTIONS_PARSE_BYTES_LOOSE = 2048
constant JSONCOMPAT_OPTIONS_PARSE_TIME_LOOSE = 4096

record JsonCompatOptions {
    flags: [string],
}

record RawMessage {
    text: string,
}

record UnmarshalFieldError {
    key: string,
    type_name: string,
    field: string,
}

function jsoncompat_default_options() -> JsonCompatOptions {
    return JsonCompatOptions(flags: [])
}

function jsoncompat_add_option(options: JsonCompatOptions, flag: string) -> JsonCompatOptions {
    let mutable flags = options.flags
    let mutable found = false
    let mutable i = 0
    while i < flags.length() {
        if flags[i] == flag then { found = true }
        i += 1
    }
    if not found then { flags.push(flag) }
    return JsonCompatOptions(flags: flags)
}

function jsoncompat_has_option(options: JsonCompatOptions, flag: string) -> boolean {
    let mutable i = 0
    while i < options.flags.length() {
        if options.flags[i] == flag then { return true }
        i += 1
    }
    return false
}

function jsoncompat_format_byte_array_as_array(options: JsonCompatOptions) -> JsonCompatOptions {
    return jsoncompat_add_option(options, "FormatByteArrayAsArray")
}
function jsoncompat_format_bytes_with_legacy_semantics(options: JsonCompatOptions) -> JsonCompatOptions {
    return jsoncompat_add_option(options, "FormatBytesWithLegacySemantics")
}
function jsoncompat_format_duration_as_nano(options: JsonCompatOptions) -> JsonCompatOptions {
    return jsoncompat_add_option(options, "FormatDurationAsNano")
}
function jsoncompat_stringify_with_legacy_semantics(options: JsonCompatOptions) -> JsonCompatOptions {
    return jsoncompat_add_option(options, "StringifyWithLegacySemantics")
}
function jsoncompat_merge_with_legacy_semantics(options: JsonCompatOptions) -> JsonCompatOptions {
    return jsoncompat_add_option(options, "MergeWithLegacySemantics")
}
function jsoncompat_omit_empty_with_legacy_semantics(options: JsonCompatOptions) -> JsonCompatOptions {
    return jsoncompat_add_option(options, "OmitEmptyWithLegacySemantics")
}
function jsoncompat_report_errors_with_legacy_semantics(options: JsonCompatOptions) -> JsonCompatOptions {
    return jsoncompat_add_option(options, "ReportErrorsWithLegacySemantics")
}
function jsoncompat_unmarshal_array_from_any_length(options: JsonCompatOptions) -> JsonCompatOptions {
    return jsoncompat_add_option(options, "UnmarshalArrayFromAnyLength")
}
function jsoncompat_parse_bytes_with_loose_rfc4648(options: JsonCompatOptions) -> JsonCompatOptions {
    return jsoncompat_add_option(options, "ParseBytesWithLooseRFC4648")
}
function jsoncompat_parse_time_with_loose_rfc3339(options: JsonCompatOptions) -> JsonCompatOptions {
    return jsoncompat_add_option(options, "ParseTimeWithLooseRFC3339")
}
function jsoncompat_call_methods_with_legacy_semantics(options: JsonCompatOptions) -> JsonCompatOptions {
    return jsoncompat_add_option(options, "CallMethodsWithLegacySemantics")
}

record JsonCompatDecoder {
    state: JsonDecodeState,
    disallow_unknown_fields: boolean,
    use_number: boolean,
    options: JsonCompatOptions,
}

record JsonCompatEncoder {
    escape_html: boolean,
    indent: string,
    prefix: string,
    out: string,
    options: JsonCompatOptions,
}

function jsoncompat_new_decoder(text: string, options: JsonCompatOptions = jsoncompat_default_options()) -> JsonCompatDecoder {
    return JsonCompatDecoder(
        state: jsonio.new_decode_state(text),
        disallow_unknown_fields: jsoncompat_has_option(options, "DisallowUnknownFields"),
        use_number: jsoncompat_has_option(options, "UseNumber"),
        options: options)
}

function jsoncompat_decoder_disallow_unknown_fields(mutable decoder: JsonCompatDecoder) {
    decoder.disallow_unknown_fields = true
}

function jsoncompat_decoder_use_number(mutable decoder: JsonCompatDecoder) {
    decoder.use_number = true
}

function jsoncompat_decoder_decode(decoder: JsonCompatDecoder) -> Result<JsonValue, Error> {
    return json.parse(decoder.state.text)
}

function jsoncompat_new_encoder(options: JsonCompatOptions = jsoncompat_default_options()) -> JsonCompatEncoder {
    return JsonCompatEncoder(escape_html: true, indent: "", prefix: "", out: "", options: options)
}

function jsoncompat_encoder_set_escape_html(mutable encoder: JsonCompatEncoder, escape: boolean) {
    encoder.escape_html = escape
}

function jsoncompat_encoder_set_indent(mutable encoder: JsonCompatEncoder, prefix: string, indent: string) {
    encoder.prefix = prefix
    encoder.indent = indent
}

function jsoncompat_encoder_encode(mutable encoder: JsonCompatEncoder, value: JsonValue) -> Result<string, Error> {
    let pretty = encoder.indent.length() > 0
    let text = json.stringify_ext(value, pretty, encoder.escape_html, true, encoder.prefix, encoder.indent, false, false)
    return Result.ok(value: text)
}

function jsoncompat_unmarshal_field_error_string(e: UnmarshalFieldError) -> string {
    return "json: cannot unmarshal field " + e.field + " of type " + e.type_name
}

function jsoncompat_number_marshal_json_to(number: JsonNumber) -> Result<string, Error> {
    return Result.ok(value: json.number_text(number))
}

function jsoncompat_number_unmarshal_json_from(text: string) -> Result<JsonNumber, Error> {
    return json.parse_number(text)
}

function jsoncompat_raw_message_marshal(raw: RawMessage) -> Result<string, Error> {
    if not jsontext.value_is_valid(raw.text) then {
        return Result.error(problem: errors.new(kind: ErrorKind.invalid_data, message: "json: invalid RawMessage"))
    }
    return Result.ok(value: raw.text)
}

function jsoncompat_raw_message_unmarshal(raw: RawMessage, text: string) -> Result<RawMessage, Error> {
    if not jsontext.value_is_valid(text) then {
        return Result.error(problem: errors.new(kind: ErrorKind.invalid_data, message: "json: invalid RawMessage"))
    }
    return Result.ok(value: RawMessage(text: text))
}

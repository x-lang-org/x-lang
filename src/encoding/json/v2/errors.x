// Copyright 2020 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.
//go:build goexperiment.jsonv2

// Translated from go1.27.5 src/encoding/json/v2/errors.go
module json

import cmp
import errors
import fmt
import io
import reflect
import strconv
import strings
import sync
import encoding.json.internal.jsonflags
import encoding.json.internal.jsonopts
import encoding.json.internal.jsonwire
import encoding.json.jsontext

// err_unknown_name indicates that a JSON object member could not be
// unmarshaled because the name is not known to the target Go struct.
// This error is directly wrapped within a `SemanticError` when produced.
// The name of an unknown JSON object member can be extracted as:
// err := ...
// serr, ok := errors.AsType[*json.SemanticError](err)
// if ok && serr.Err == json.ErrUnknownName {
// ptr := serr.JSONPointer // JSON pointer to unknown name
// name := ptr.LastToken() // unknown name itself
// ...
// }
// This error is only returned if `reject_unknown_members` is true.
export let err_unknown_name = errors::new("unknown object member name")

// err_ambiguous_name indicates a JSON object member could be unmarshal
// into multiple candidate Go struct fields.
let err_ambiguous_name = errors::new("ambiguous object member name")

const ERROR_PREFIX = "json: "

function is_semantic_error(err: Error) -> boolean {
    let (_, ok) = try_as<&SemanticError>(err)
    return ok
}

function is_syntactic_error(err: Error) -> boolean {
    let (_, ok) = try_as<&jsontext::SyntacticError>(err)
    return ok
}

// is_fatal_error reports whether this error must terminate arshaling.
// All errors are considered fatal unless operating under
// `jsonflags::REPORT_ERRORS_WITH_LEGACY_SEMANTICS` in which case only
// syntactic errors and I/O errors are considered fatal.
function is_fatal_error(err: Error, flags: jsonflags::Flags) -> boolean {
    return not flags.get(jsonflags::REPORT_ERRORS_WITH_LEGACY_SEMANTICS) or is_syntactic_error(err) or export_item.is_io_error(err)
}

// SemanticError describes an error determining the meaning
// of JSON data as Go data, or vice versa.
// If a `Marshaler`, `MarshalerTo`, `Unmarshaler`, or `UnmarshalerFrom` method
// returns a SemanticError when called by the [json] package,
// then the ByteOffset, JSONPointer, and GoType fields are automatically
// populated by the calling context if they are the zero value.
// The contents of this error as produced by this package may change over time.
export struct SemanticError {
    require_keyed_literals: RequireKeyedLiterals,
    non_comparable: NonComparable,
    action: string,
    export byte_offset: int64,
    export json_pointer: jsontext::Pointer,
    export json_kind: jsontext::Kind,
    export json_value: jsontext::Value,
    export go_type: reflect::Type,
    export err: Error,
}

// Coder is implemented by `jsontext::Encoder` or `jsontext::Decoder`.
interface Coder {
    function stack_pointer() -> jsontext::Pointer
    function options() -> Options
}

// new_invalid_format_error constructs a SemanticError because
// the current type t cannot handle the provided options format.
// This function must be called before producing or consuming the next value.
// If `jsonflags::REPORT_ERRORS_WITH_LEGACY_SEMANTICS` is specified,
// then this automatically skips the next value when unmarshaling
// to ensure that the value is fully consumed.
function new_invalid_format_error(c: Coder, t: reflect::Type) -> Error {
    let mutable err = fmt::errorf("invalid format flag %q", (assert_as<&jsonopts::Struct>(c.options())).arshal_values.format)
    when c is {
        &jsontext::Encoder as c => {
            err = new_marshal_error_before(c, t, err)
        }
        &jsontext::Decoder as c => {
            err = new_unmarshal_error_before_with_skipping(c, t, err)
        }
    }
    return err
}

// new_marshal_error_before wraps err in a SemanticError assuming that e
// is positioned right before the next token or value, which causes an error.
function new_marshal_error_before(mutable e: &jsontext::Encoder, t: reflect::Type, err: Error) -> Error {
    return &SemanticError {
        action: "marshal",
        go_type: t,
        err: to_unexpected_eof(err),
        byte_offset: e.output_offset() + (export_item.encoder(e).count_next_delim_whitespace() as int64),
        json_pointer: export_item.encoder(e).append_stack_pointer(nil, +1) as jsontext::Pointer,
    }
}

// err_legacy_ignored_error is a placeholder used for errors past the first encountered
// during decoding. When `jsonflags::REPORT_ERRORS_WITH_LEGACY_SEMANTICS` is specified,
// decoding proceeds after recoverable errors, and the first error encountered is returned.
// Rather than creating and discarding errors (including expensive JSONPointers) that
// will be thrown away, we use this placeholder for everything after the first error.
// This error should never be user-visible.
let err_legacy_ignored_error = errors::new("json: error ignored due to prior error (BUG)")

// maybe_new_unmarshal_error returns f() if this is the first error for this decode,
// or errLegacyIgnoredError otherwise.
function maybe_new_unmarshal_error(d: &jsontext::Decoder, f: () -> Error) -> Error {
    let mutable xd = export_item.decoder(d)
    if not xd.struct.flags.get(jsonflags::REPORT_ERRORS_WITH_LEGACY_SEMANTICS) {
        return f()
    }
    if not xd.has_prior_err {
        xd.has_prior_err = true
        return f()
    }
    return err_legacy_ignored_error
}

// new_unmarshal_error_before wraps err in a SemanticError assuming that d
// is positioned right before the next token or value, which causes an error.
// It does not record the next JSON kind as this error is used to indicate
// the receiving Go value is invalid to unmarshal into (and not a JSON error).
// However, if `jsonflags::REPORT_ERRORS_WITH_LEGACY_SEMANTICS` is specified,
// then it does record the next JSON kind for historical reporting reasons.
function new_unmarshal_error_before(mutable d: &jsontext::Decoder, t: reflect::Type, err: Error) -> Error {
    return maybe_new_unmarshal_error(d, function() -> Error {
        let mutable k: jsontext::Kind = 0
        if export_item.decoder(d).struct.flags.get(jsonflags::REPORT_ERRORS_WITH_LEGACY_SEMANTICS) {
            k = d.peek_kind()
        }
        return &SemanticError {
            action: "unmarshal",
            go_type: t,
            err: to_unexpected_eof(err),
            byte_offset: d.input_offset() + (export_item.decoder(d).count_next_delim_whitespace() as int64),
            json_pointer: export_item.decoder(d).append_stack_pointer(nil, +1) as jsontext::Pointer,
            json_kind: k,
        }
    })
}

// new_unmarshal_error_before_with_skipping is like `new_unmarshal_error_before`,
// but automatically skips the next value if
// `jsonflags::REPORT_ERRORS_WITH_LEGACY_SEMANTICS` is specified.
function new_unmarshal_error_before_with_skipping(d: &jsontext::Decoder, t: reflect::Type, mutable err: Error) -> Error {
    err = new_unmarshal_error_before(d, t, err)
    if export_item.decoder(d).struct.flags.get(jsonflags::REPORT_ERRORS_WITH_LEGACY_SEMANTICS) {
        {
            let err2 = export_item.decoder(d).skip_value()
            if err2 != nil {
                return err2
            }
        }
    }
    return err
}

// new_unmarshal_error_after wraps err in a SemanticError assuming that d
// is positioned right after the previous token or value, which caused an error.
function new_unmarshal_error_after(mutable d: &jsontext::Decoder, t: reflect::Type, err: Error) -> Error {
    return maybe_new_unmarshal_error(d, function() -> Error {
        let tok_or_val = export_item.decoder(d).decode_buffer.previous_token_or_value()
        let mutable byte_offset = d.input_offset() - (tok_or_val.length() as int64)
        if export_item.decoder(d).struct.flags.get(jsonflags::REPORT_ERRORS_WITH_LEGACY_SEMANTICS) {
            {
                let k = (tok_or_val as jsontext::Value).kind()
                if k == '[' or k == '{' {
                    byte_offset += 1
                } else {
                    byte_offset += tok_or_val.length() as int64
                }
            }
        }
        return &SemanticError {
            action: "unmarshal",
            go_type: t,
            err: to_unexpected_eof(err),
            byte_offset: byte_offset,
            json_pointer: export_item.decoder(d).append_stack_pointer(nil, -1) as jsontext::Pointer,
            json_kind: (tok_or_val as jsontext::Value).kind(),
        }
    })
}

// new_unmarshal_error_after_with_value wraps err in a SemanticError assuming that d
// is positioned right after the previous token or value, which caused an error.
// It also stores a copy of the last JSON value if it is a string or number.
function new_unmarshal_error_after_with_value(d: &jsontext::Decoder, t: reflect::Type, mutable err: Error) -> Error {
    err = new_unmarshal_error_after(d, t, err)
    {
        let (mutable serr, ok) = try_as<&SemanticError>(err)
        if ok and (serr.json_kind == '"' or serr.json_kind == '0') {
            serr.json_value = (export_item.decoder(d).decode_buffer.previous_token_or_value() as jsontext::Value).clone()
        }
    }
    return err
}

// new_unmarshal_error_after_with_skipping is like `new_unmarshal_error_after`,
// but automatically skips the remainder of the current value if
// `jsonflags::REPORT_ERRORS_WITH_LEGACY_SEMANTICS` is specified.
function new_unmarshal_error_after_with_skipping(d: &jsontext::Decoder, t: reflect::Type, mutable err: Error) -> Error {
    err = new_unmarshal_error_after(d, t, err)
    if export_item.decoder(d).struct.flags.get(jsonflags::REPORT_ERRORS_WITH_LEGACY_SEMANTICS) {
        {
            let err2 = export_item.decoder(d).skip_value_remainder()
            if err2 != nil {
                return err2
            }
        }
    }
    return err
}

// new_semantic_error_with_position wraps err in a SemanticError assuming that
// the error occurred at the provided depth, and length.
// If err is already a SemanticError, then position information is only
// injected if it is currently unpopulated.
// If the position is unpopulated, it is ambiguous where the error occurred
// in the user code, whether it was before or after the current position.
// For the byte offset, we assume that the error occurred before the last read
// token or value when decoding, or before the next value when encoding.
// For the JSON pointer, we point to the parent object or array unless
// we can be certain that it happened with an object member.
// This is used to annotate errors returned by user-provided
// v2 MarshalJSON or UnmarshalJSON methods or functions.
function new_semantic_error_with_position(c: Coder, t: reflect::Type, prev_depth: integer, prev_length: int64, err: Error) -> Error {
    let (mutable serr, _) = try_as<&SemanticError>(err)
    if serr == nil {
        serr = &SemanticError { err: err }
    }
    serr.err = to_unexpected_eof(serr.err)
    let mutable curr_depth: integer = 0
    let mutable curr_length: int64 = 0
    let mutable coder_state: interface { function append_stack_pointer(_: [byte], _: integer) -> [byte] } = nil
    let mutable offset: int64 = 0
    when c is {
        &jsontext::Encoder as c => {
            let e = export_item.encoder(c)
            serr.action = cmp::or_else(serr.action, "marshal")
            (curr_depth, curr_length) = e.state.tokens.depth_length()
            offset = c.output_offset() + (export_item.encoder(c).count_next_delim_whitespace() as int64)
            coder_state = e
        }
        &jsontext::Decoder as c => {
            let mutable d = export_item.decoder(c)
            serr.action = cmp::or_else(serr.action, "unmarshal")
            (curr_depth, curr_length) = d.state.tokens.depth_length()
            let tok_or_val = d.decode_buffer.previous_token_or_value()
            offset = c.input_offset() - (tok_or_val.length() as int64)
            if (prev_depth == curr_depth and prev_length == curr_length) or tok_or_val.length() == 0 {
                offset = c.input_offset() + (export_item.decoder(c).count_next_delim_whitespace() as int64)
            }
            coder_state = d
        }
    }
    serr.byte_offset = cmp::or_else(serr.byte_offset, offset)
    if serr.json_pointer == "" {
        let mutable where = 0
        when {
            prev_depth == curr_depth and prev_length + 0 == curr_length => {
                where = +1
            }
            prev_depth == curr_depth and prev_length + 1 == curr_length => {
                where = -1
            }
        }
        serr.json_pointer = coder_state.append_stack_pointer(nil, where) as jsontext::Pointer
    }
    serr.go_type = cmp::or_else(serr.go_type, t)
    return serr
}

// collapse_semantic_errors collapses double SemanticErrors at the outer levels
// into a single SemanticError by preserving the inner error,
// but prepending the ByteOffset and JSONPointer with the outer error.
// For example:
// collapseSemanticErrors(&SemanticError{
// ByteOffset:  len64(`[0,{"alpha":[0,1,`),
// JSONPointer: "/1/alpha/2",
// GoType:      reflect.TypeFor[outerType](),
// Err: &SemanticError{
// ByteOffset:  len64(`{"foo":"bar","fizz":[0,`),
// JSONPointer: "/fizz/1",
// GoType:      reflect.TypeFor[innerType](),
// Err:         ...,
// },
// })
// results in:
// &SemanticError{
// ByteOffset:  len64(`[0,{"alpha":[0,1,`) + len64(`{"foo":"bar","fizz":[0,`),
// JSONPointer: "/1/alpha/2" + "/fizz/1",
// GoType:      reflect.TypeFor[innerType](),
// Err:         ...,
// }
// This is used to annotate errors returned by user-provided
// v1 MarshalJSON or UnmarshalJSON methods with precise position information
// if they themselves happened to return a SemanticError.
// Since MarshalJSON and UnmarshalJSON are not operating on the root JSON value,
// their positioning must be relative to the nested JSON value
// returned by UnmarshalJSON or passed to MarshalJSON.
// Therefore, we can construct an absolute position by concatenating
// the outer with the inner positions.
// Note that we do not use collapseSemanticErrors with user-provided functions
// that take in an `jsontext::Encoder` or `jsontext::Decoder` since they contain
// methods to report position relative to the root JSON value.
// We assume user-constructed errors are correctly precise about position.
function collapse_semantic_errors(err: Error) -> Error {
    {
        let (mutable serr1, ok) = try_as<&SemanticError>(err)
        if ok {
            {
                let (mutable serr2, ok) = try_as<&SemanticError>(serr1.err)
                if ok {
                    serr2.byte_offset = serr1.byte_offset + serr2.byte_offset
                    serr2.json_pointer = serr1.json_pointer + serr2.json_pointer
                    *serr1 = *serr2
                }
            }
        }
    }
    return err
}

function wrap_err_unsupported(err: Error, what: string) -> Error {
    if errors::is(err, errors::err_unsupported) {
        return errors::new(what + " may not return errors.ErrUnsupported")
    }
    return err
}

// error_modal_verb is a modal verb like "cannot" or "unable to".
// Once per process, Hyrum-proof the error message by deliberately
// switching between equivalent renderings of the same error message.
// The randomization is tied to the Hyrum-proofing already applied
// on map iteration in Go.
let error_modal_verb = sync::once_value(function() -> string {
    for phrase in { "cannot": struct {}, "unable to": struct {} }.keys() {
        return phrase
    }
    return ""
})

export function (e: &SemanticError).error() -> string {
    let mutable sb = strings::Builder {}
    sb.write_string(ERROR_PREFIX)
    sb.write_string(error_modal_verb())
    let mutable preposition: string = ""
    when e.action is {
        "marshal" => {
            sb.write_string(" marshal")
            preposition = " from"
        }
        "unmarshal" => {
            sb.write_string(" unmarshal")
            preposition = " into"
        }
        _ => {
            sb.write_string(" handle")
            preposition = " with"
        }
    }
    when e.json_kind is {
        'n' => {
            sb.write_string(" JSON null")
        }
        'f' | 't' => {
            sb.write_string(" JSON boolean")
        }
        '"' => {
            sb.write_string(" JSON string")
        }
        '0' => {
            sb.write_string(" JSON number")
        }
        '{' | '}' => {
            sb.write_string(" JSON object")
        }
        '[' | ']' => {
            sb.write_string(" JSON array")
        }
        _ => {
            if e.action == "" {
                preposition = ""
            }
        }
    }
    if e.json_value.length() > 0 and e.json_value.length() < 100 {
        sb.write_byte(' ')
        sb.write(e.json_value)
    }
    if e.go_type != nil {
        let mutable type_string = e.go_type.string()
        if type_string.length() > 100 {
            type_string = e.go_type.kind().string()
            if e.go_type.kind() == reflect::STRUCT and e.go_type.name() == "" {
                for i in 0..<e.go_type.num_field() {
                    {
                        let pkg_path = e.go_type.field(i).pkg_path
                        if pkg_path != "" {
                            type_string = pkg_path[strings::last_index_byte(pkg_path, '/') + "/".length()..] + ".struct"
                            break
                        }
                    }
                }
            }
        }
        sb.write_string(preposition)
        sb.write_string(" Go ")
        sb.write_string(type_string)
    }
    if e.err == err_unknown_name or e.err == err_ambiguous_name {
        sb.write_string(": ")
        sb.write_string(e.err.error())
        sb.write_string(" ")
        sb.write_string(strconv::quote(e.json_pointer.last_token()))
        {
            let parent = e.json_pointer.parent()
            if parent != "" {
                sb.write_string(" within ")
                sb.write_string(strconv::quote(jsonwire::truncate_pointer(parent as string, 100)))
            }
        }
        return sb.string()
    }
    {
        let (serr, _) = try_as<&jsontext::SyntacticError>(e.err)
        when {
            e.json_pointer != "" => {
                if serr == nil or not e.json_pointer.contains(serr.json_pointer) {
                    sb.write_string(" within ")
                    sb.write_string(strconv::quote(jsonwire::truncate_pointer(e.json_pointer as string, 100)))
                }
            }
            e.byte_offset > 0 => {
                if serr == nil or not (e.byte_offset <= serr.byte_offset) {
                    sb.write_string(" after offset ")
                    sb.write_string(strconv::format_int(e.byte_offset, 10))
                }
            }
        }
    }
    if e.err != nil {
        let mutable err_string = e.err.error()
        if is_syntactic_error(e.err) {
            err_string = strings::trim_prefix(err_string, "jsontext: ")
        }
        sb.write_string(": ")
        sb.write_string(err_string)
    }
    return sb.string()
}

export function (e: &SemanticError).unwrap() -> Error {
    return e.err
}

function new_duplicate_name_error(mutable ptr: jsontext::Pointer, quoted_name: [byte], offset: int64) -> Error {
    if quoted_name != nil {
        let (name, _) = jsonwire::append_unquote(nil, quoted_name)
        ptr = ptr.append_token(name as string)
    }
    return &jsontext::SyntacticError { byte_offset: offset, json_pointer: ptr, err: jsontext::err_duplicate_name }
}

// to_unexpected_eof converts `io::eof` to `io::err_unexpected_eof`.
function to_unexpected_eof(err: Error) -> Error {
    if err == io::eof {
        return io::err_unexpected_eof
    }
    return err
}

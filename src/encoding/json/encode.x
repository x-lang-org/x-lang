// Copyright 2010 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.
//go:build !goexperiment.jsonv2
// Package json implements encoding and decoding of JSON as defined in RFC 7159.
// The mapping between JSON and Go values is described in the documentation for
// the Marshal and Unmarshal functions.
//
// See "JSON and Go" for an introduction to this package:
// https://golang.org/doc/articles/json_and_go.html
//
// # Security Considerations
//
// The JSON standard (RFC 7159) is lax in its definition of a number of parser
// behaviors. As such, many JSON parsers behave differently in various
// scenarios. These differences in parsers mean that systems that use multiple
// independent JSON parser implementations may parse the same JSON object in
// differing ways.
//
// Systems that rely on a JSON object being parsed consistently for security
// purposes should be careful to understand the behaviors of this parser, as
// well as how these behaviors may cause interoperability issues with other
// parser implementations.
//
// Due to the Go Backwards Compatibility promise (https://go.dev/doc/go1compat)
// there are a number of behaviors this package exhibits that may cause
// interoperability issues, but cannot be changed. In particular the following
// parsing behaviors may cause issues:
//
//   - If a JSON object contains duplicate keys, keys are processed in the order
//     they are observed, meaning later values will replace or be merged into
//     prior values, depending on the field type (in particular maps and structs
//     will have values merged, while other types have values replaced).
//   - When parsing a JSON object into a Go struct, keys are considered in a
//     case-insensitive fashion.
//   - When parsing a JSON object into a Go struct, unknown keys in the JSON
//     object are ignored (unless a [Decoder] is used and
//     [Decoder.DisallowUnknownFields] has been called).
//   - Invalid UTF-8 bytes in JSON strings are replaced by the Unicode
//     replacement character.
//   - Large JSON number integers will lose precision when unmarshaled into
//     floating-point types.

// Translated from go1.27.5 src/encoding/json/encode.go
module json

import bytes
import cmp
import encoding
import encoding.base64
import fmt
import math
import reflect
import slices
import strconv
import strings
import sync
import unicode
import unicode.utf8
import io

// marshal returns the JSON encoding of v.
// Marshal traverses the value v recursively.
// If an encountered value implements `Marshaler`
// and is not a nil pointer, Marshal calls `Marshaler.marshal_json`
// to produce JSON. If no `Marshaler.marshal_json` method is present but the
// value implements `encoding::TextMarshaler` instead, Marshal calls
// [encoding.TextMarshaler.MarshalText] and encodes the result as a JSON string.
// The nil pointer exception is not strictly necessary
// but mimics a similar, necessary exception in the behavior of
// `Unmarshaler.unmarshal_json`.
// Otherwise, Marshal uses the following type-dependent default encodings:
// Boolean values encode as JSON booleans.
// Floating point, integer, and [Number] values encode as JSON numbers.
// NaN and +/-Inf values will return an `UnsupportedValueError`.
// String values encode as JSON strings coerced to valid UTF-8,
// replacing invalid bytes with the Unicode replacement character.
// So that the JSON will be safe to embed inside HTML <script> tags,
// the string is encoded using [HTMLEscape],
// which replaces "<", ">", "&", U+2028, and U+2029 are escaped
// to "\u003c","\u003e", "\u0026", "\u2028", and "\u2029".
// This replacement can be disabled when using an [Encoder],
// by calling [Encoder.SetEscapeHTML](false).
// Array and slice values encode as JSON arrays, except that
// [byte] encodes as a base64-encoded string, and a nil slice
// encodes as the null JSON value.
// Struct values encode as JSON objects.
// Each exported struct field becomes a member of the object, using the
// field name as the object key, unless the field is omitted for one of the
// reasons given below.
// The encoding of each struct field can be customized by the format string
// stored under the "json" key in the struct field's tag.
// The format string gives the name of the field, possibly followed by a
// comma-separated list of options. The name may be empty in order to
// specify options without overriding the default field name.
// The "omitempty" option specifies that the field should be omitted
// from the encoding if the field has an empty value, defined as
// false, 0, a nil pointer, a nil interface value, and any array,
// slice, map, or string of length zero.
// As a special case, if the field tag is "-", the field is always omitted.
// Note that a field with name "-" can still be generated using the tag "-,".
// Examples of struct field tags and their meanings:
// // Field appears in JSON as key "myName".
// Field int `json:"myName"`
// // Field appears in JSON as key "myName" and
// // the field is omitted from the object if its value is empty,
// // as defined above.
// Field int `json:"myName,omitempty"`
// // Field appears in JSON as key "Field" (the default), but
// // the field is skipped if empty.
// // Note the leading comma.
// Field int `json:",omitempty"`
// // Field is ignored by this package.
// Field int `json:"-"`
// // Field appears in JSON as key "-".
// Field int `json:"-,"`
// The "omitzero" option specifies that the field should be omitted
// from the encoding if the field has a zero value, according to rules:
// 1) If the field type has an "IsZero() bool" method, that will be used to
// determine whether the value is zero.
// 2) Otherwise, the value is zero if it is the zero value for its type.
// If both "omitempty" and "omitzero" are specified, the field will be omitted
// if the value is either empty or zero (or both).
// The "string" option signals that a field is stored as JSON inside a
// JSON-encoded string. It applies only to fields of string, floating point,
// integer, or boolean types. This extra level of encoding is sometimes used
// when communicating with JavaScript programs:
// Int64String int64 `json:",string"`
// The key name will be used if it's a non-empty string consisting of
// only Unicode letters, digits, and ASCII punctuation except quotation
// marks, backslash, and comma.
// Embedded struct fields are usually marshaled as if their inner exported fields
// were fields in the outer struct, subject to the usual Go visibility rules amended
// as described in the next paragraph.
// An anonymous struct field with a name given in its JSON tag is treated as
// having that name, rather than being anonymous.
// An anonymous struct field of interface type is treated the same as having
// that type as its name, rather than being anonymous.
// The Go visibility rules for struct fields are amended for JSON when
// deciding which field to marshal or unmarshal. If there are
// multiple fields at the same level, and that level is the least
// nested (and would therefore be the nesting level selected by the
// usual Go rules), the following extra rules apply:
// 1) Of those fields, if any are JSON-tagged, only tagged fields are considered,
// even if there are multiple untagged fields that would otherwise conflict.
// 2) If there is exactly one field (tagged or not according to the first rule), that is selected.
// 3) Otherwise there are multiple fields, and all are ignored; no error occurs.
// Handling of anonymous struct fields is new in Go 1.1.
// Prior to Go 1.1, anonymous struct fields were ignored. To force ignoring of
// an anonymous struct field in both current and earlier versions, give the field
// a JSON tag of "-".
// Map values encode as JSON objects. The map's key type must either be a
// string, an integer type, or implement `encoding::TextMarshaler`. The map keys
// are sorted and used as JSON object keys by applying the following rules,
// subject to the UTF-8 coercion described for string values above:
// - keys of any string type are used directly
// - keys that implement `encoding::TextMarshaler` are marshaled
// - integer keys are converted to strings
// Pointer values encode as the value pointed to.
// A nil pointer encodes as the null JSON value.
// Interface values encode as the value contained in the interface.
// A nil interface value encodes as the null JSON value.
// Channel, complex, and function values cannot be encoded in JSON.
// Attempting to encode such a value causes Marshal to return
// an `UnsupportedTypeError`.
// JSON cannot represent cyclic data structures and Marshal does not
// handle them. Passing cyclic structures to Marshal will result in
// an error.
export function marshal(v: any) -> ([byte], Error) {
    let mutable e = new_encode_state()
    defer encode_state_pool.put(e)
    let err = e.marshal(v, EncOpts { escape_html: true })
    if err != nil {
        return (nil, err)
    }
    let buf = (nil as [byte]).extend(e.buffer.bytes())
    return (buf, nil)
}

// marshal_indent is like `marshal` but applies [Indent] to format the output.
// Each JSON element in the output will begin on a new line beginning with prefix
// followed by one or more copies of indent according to the indentation nesting.
export function marshal_indent(v: any, prefix: string, indent: string) -> ([byte], Error) {
    let (b, mutable err) = marshal(v)
    if err != nil {
        return (nil, err)
    }
    let mutable b2 = ([byte])::with_capacity(indent_growth_factor * b.length())
    (b2, err) = append_indent(b2, b, prefix, indent)
    if err != nil {
        return (nil, err)
    }
    return (b2, nil)
}

// Marshaler is the interface implemented by types that
// can marshal themselves into valid JSON.
export interface Marshaler {
    function marshal_json() -> ([byte], Error)
}

// An UnsupportedTypeError is returned by `marshal` when attempting
// to encode an unsupported value type.
export struct UnsupportedTypeError {
    export type: reflect::Type,
}

export function (e: &UnsupportedTypeError).error() -> string {
    return "json: unsupported type: " + e.type.string()
}

// An UnsupportedValueError is returned by `marshal` when attempting
// to encode an unsupported value.
export struct UnsupportedValueError {
    export value: reflect::Value,
    export str: string,
}

export function (e: &UnsupportedValueError).error() -> string {
    return "json: unsupported value: " + e.str
}

// Before Go 1.2, an InvalidUTF8Error was returned by `marshal` when
// attempting to encode a string value with invalid UTF-8 sequences.
// As of Go 1.2, `marshal` instead coerces the string to valid UTF-8 by
// replacing invalid bytes with the Unicode replacement character U+FFFD.
// Deprecated: No longer used; kept for compatibility.
export struct InvalidUTF8Error {
    export s: string,
}

export function (e: &InvalidUTF8Error).error() -> string {
    return "json: invalid UTF-8 in string: " + strconv::quote(e.s)
}

// A MarshalerError represents an error from calling a
// `Marshaler.marshal_json` or [encoding.TextMarshaler.MarshalText] method.
export struct MarshalerError {
    export type: reflect::Type,
    export err: Error,
    source_func: string,
}

export function (e: &MarshalerError).error() -> string {
    let mutable src_func = e.source_func
    if src_func == "" {
        src_func = "MarshalJSON"
    }
    return "json: error calling " + src_func + " for type " + e.type.string() + ": " + e.err.error()
}

// MarshalerError.unwrap returns the underlying error.
export function (e: &MarshalerError).unwrap() -> Error {
    return e.err
}

const HEX = "0123456789abcdef"

// An encodeState encodes JSON into a bytes.Buffer.
struct EncodeState {
    export buffer: bytes::Buffer,
    ptr_level: uint,
    ptr_seen: {any: struct {}},
}

export function (self_recv: &EncodeState).available() -> integer {
    return self_recv.buffer.available()
}

export function (self_recv: &EncodeState).available_buffer() -> [byte] {
    return self_recv.buffer.available_buffer()
}

export function (self_recv: &EncodeState).bytes() -> [byte] {
    return self_recv.buffer.bytes()
}

export function (self_recv: &EncodeState).cap() -> integer {
    return self_recv.buffer.cap()
}

export function (self_recv: &EncodeState).grow(n: integer) {
    self_recv.buffer.grow(n)
}

export function (self_recv: &EncodeState).len() -> integer {
    return self_recv.buffer.len()
}

export function (self_recv: &EncodeState).next(n: integer) -> [byte] {
    return self_recv.buffer.next(n)
}

export function (self_recv: &EncodeState).peek(n: integer) -> ([byte], Error) {
    return self_recv.buffer.peek(n)
}

export function (self_recv: &EncodeState).read(p: [byte]) -> (integer, Error) {
    return self_recv.buffer.read(p)
}

export function (self_recv: &EncodeState).read_byte() -> (byte, Error) {
    return self_recv.buffer.read_byte()
}

export function (self_recv: &EncodeState).read_bytes(delim: byte) -> ([byte], Error) {
    return self_recv.buffer.read_bytes(delim)
}

export function (self_recv: &EncodeState).read_from(r: io::Reader) -> (int64, Error) {
    return self_recv.buffer.read_from(r)
}

export function (self_recv: &EncodeState).read_rune() -> (int32, integer, Error) {
    return self_recv.buffer.read_rune()
}

export function (self_recv: &EncodeState).read_string(delim: byte) -> (string, Error) {
    return self_recv.buffer.read_string(delim)
}

export function (self_recv: &EncodeState).reset() {
    self_recv.buffer.reset()
}

export function (self_recv: &EncodeState).string() -> string {
    return self_recv.buffer.string()
}

export function (self_recv: &EncodeState).truncate(n: integer) {
    self_recv.buffer.truncate(n)
}

export function (self_recv: &EncodeState).unread_byte() -> Error {
    return self_recv.buffer.unread_byte()
}

export function (self_recv: &EncodeState).unread_rune() -> Error {
    return self_recv.buffer.unread_rune()
}

export function (self_recv: &EncodeState).write(p: [byte]) -> (integer, Error) {
    return self_recv.buffer.write(p)
}

export function (self_recv: &EncodeState).write_byte(c: byte) -> Error {
    return self_recv.buffer.write_byte(c)
}

export function (self_recv: &EncodeState).write_rune(r: int32) -> (integer, Error) {
    return self_recv.buffer.write_rune(r)
}

export function (self_recv: &EncodeState).write_string(s: string) -> (integer, Error) {
    return self_recv.buffer.write_string(s)
}

export function (self_recv: &EncodeState).write_to(w: io::Writer) -> (int64, Error) {
    return self_recv.buffer.write_to(w)
}

const START_DETECTING_CYCLES_AFTER = 1000

let mutable encode_state_pool: sync::Pool

function new_encode_state() -> &EncodeState {
    {
        let v = encode_state_pool.get()
        if v != nil {
            let mutable e = assert_as<&EncodeState>(v)
            e.buffer.reset()
            if e.ptr_seen.length() > 0 {
                panic("ptrEncoder.encode should have emptied ptrSeen via defers")
            }
            e.ptr_level = 0
            return e
        }
    }
    return &EncodeState { ptr_seen: ({any: struct {}})::new() }
}

// JsonError is an error wrapper type for internal use only.
// Panics with errors are wrapped in jsonError so that the top-level recover
// can distinguish intentional panics from this package.
struct JsonError {
    error_field: Error,
}

export function (self_recv: JsonError).error() -> string {
    return self_recv.error_field.error()
}

function (mutable e: &EncodeState).marshal(v: any, opts: EncOpts) -> Error {
    let mutable err: Error = nil
    _ = err
    defer function() {
        {
            let r = recover()
            if r != nil {
                {
                    let (je, ok) = try_as<JsonError>(r)
                    if ok {
                        err = je.error_field
                    } else {
                        panic(r)
                    }
                }
            }
        }
    }()
    e.reflect_value(reflect::value_of(v), opts)
    return nil
}

// EncodeState.error aborts the encoding by panicking with err wrapped in jsonError.
function (e: &EncodeState).error(err: Error) {
    panic(JsonError { error_field: err })
}

function is_empty_value(v: reflect::Value) -> boolean {
    when v.kind() is {
        reflect::ARRAY | reflect::MAP | reflect::SLICE | reflect::STRING => {
            return v.len() == 0
        }
        reflect::BOOL | reflect::INT | reflect::INT8 | reflect::INT16 | reflect::INT32 | reflect::INT64 | reflect::UINT | reflect::UINT8 | reflect::UINT16 | reflect::UINT32 | reflect::UINT64 | reflect::UINTPTR | reflect::FLOAT32 | reflect::FLOAT64 | reflect::INTERFACE | reflect::POINTER => {
            return v.is_zero()
        }
    }
    return false
}

function (e: &EncodeState).reflect_value(v: reflect::Value, opts: EncOpts) {
    value_encoder(v)(e, v, opts)
}

struct EncOpts {
    quoted: boolean,
    escape_html: boolean,
}

type EncoderFunc = (&EncodeState, reflect::Value, EncOpts) -> unit

let mutable encoder_cache: sync::Map

function value_encoder(v: reflect::Value) -> EncoderFunc {
    if not v.is_valid() {
        return invalid_value_encoder
    }
    return type_encoder(v.type())
}

function type_encoder(t: reflect::Type) -> EncoderFunc {
    {
        let (fi, ok) = encoder_cache.load(t)
        if ok {
            return assert_as<EncoderFunc>(fi)
        }
    }
    let indirect = sync::once_value(function() -> EncoderFunc {
        return new_type_encoder(t, true)
    })
    let (fi, loaded) = encoder_cache.load_or_store(t, function(e: &EncodeState, v: reflect::Value, opts: EncOpts) {
        indirect()(e, v, opts)
    } as EncoderFunc)
    if loaded {
        return assert_as<EncoderFunc>(fi)
    }
    let f = indirect()
    encoder_cache.store(t, f)
    return f
}

let marshaler_type = reflect::type_for<Marshaler>()

let text_marshaler_type = reflect::type_for<encoding::TextMarshaler>()

// new_type_encoder constructs an encoderFunc for a type.
// The returned encoder only checks CanAddr when allowAddr is true.
function new_type_encoder(t: reflect::Type, allow_addr: boolean) -> EncoderFunc {
    if t.kind() != reflect::POINTER and allow_addr and reflect::pointer_to(t).implements(marshaler_type) {
        return new_cond_addr_encoder(addr_marshaler_encoder, new_type_encoder(t, false))
    }
    if t.implements(marshaler_type) {
        return marshaler_encoder
    }
    if t.kind() != reflect::POINTER and allow_addr and reflect::pointer_to(t).implements(text_marshaler_type) {
        return new_cond_addr_encoder(addr_text_marshaler_encoder, new_type_encoder(t, false))
    }
    if t.implements(text_marshaler_type) {
        return text_marshaler_encoder
    }
    when t.kind() is {
        reflect::BOOL => {
            return bool_encoder
        }
        reflect::INT | reflect::INT8 | reflect::INT16 | reflect::INT32 | reflect::INT64 => {
            return int_encoder
        }
        reflect::UINT | reflect::UINT8 | reflect::UINT16 | reflect::UINT32 | reflect::UINT64 | reflect::UINTPTR => {
            return uint_encoder
        }
        reflect::FLOAT32 => {
            return float32_encoder
        }
        reflect::FLOAT64 => {
            return float64_encoder
        }
        reflect::STRING => {
            return string_encoder
        }
        reflect::INTERFACE => {
            return interface_encoder
        }
        reflect::STRUCT => {
            return new_struct_encoder(t)
        }
        reflect::MAP => {
            return new_map_encoder(t)
        }
        reflect::SLICE => {
            return new_slice_encoder(t)
        }
        reflect::ARRAY => {
            return new_array_encoder(t)
        }
        reflect::POINTER => {
            return new_ptr_encoder(t)
        }
        _ => {
            return unsupported_type_encoder
        }
    }
}

function invalid_value_encoder(mutable e: &EncodeState, v: reflect::Value, _: EncOpts) {
    e.buffer.write_string("null")
}

function marshaler_encoder(mutable e: &EncodeState, v: reflect::Value, opts: EncOpts) {
    if v.kind() == reflect::POINTER and v.is_nil() {
        e.buffer.write_string("null")
        return
    }
    let (m, ok) = reflect::type_assert<Marshaler>(v)
    if not ok {
        e.buffer.write_string("null")
        return
    }
    let (b, mutable err) = m.marshal_json()
    if err == nil {
        e.buffer.grow(b.length())
        let mutable out = e.buffer.available_buffer()
        (out, err) = append_compact(out, b, opts.escape_html)
        e.buffer.write(out)
    }
    if err != nil {
        e.error(&MarshalerError { type: v.type(), err: err, source_func: "MarshalJSON" })
    }
}

function addr_marshaler_encoder(mutable e: &EncodeState, v: reflect::Value, opts: EncOpts) {
    let va = v.addr()
    if va.is_nil() {
        e.buffer.write_string("null")
        return
    }
    let (m, _) = reflect::type_assert<Marshaler>(va)
    let (b, mutable err) = m.marshal_json()
    if err == nil {
        e.buffer.grow(b.length())
        let mutable out = e.buffer.available_buffer()
        (out, err) = append_compact(out, b, opts.escape_html)
        e.buffer.write(out)
    }
    if err != nil {
        e.error(&MarshalerError { type: v.type(), err: err, source_func: "MarshalJSON" })
    }
}

function text_marshaler_encoder(mutable e: &EncodeState, v: reflect::Value, opts: EncOpts) {
    if v.kind() == reflect::POINTER and v.is_nil() {
        e.buffer.write_string("null")
        return
    }
    let (m, ok) = reflect::type_assert<encoding::TextMarshaler>(v)
    if not ok {
        e.buffer.write_string("null")
        return
    }
    let (b, err) = m.marshal_text()
    if err != nil {
        e.error(&MarshalerError { type: v.type(), err: err, source_func: "MarshalText" })
    }
    e.buffer.write(append_string(e.buffer.available_buffer(), b, opts.escape_html))
}

function addr_text_marshaler_encoder(mutable e: &EncodeState, v: reflect::Value, opts: EncOpts) {
    let va = v.addr()
    if va.is_nil() {
        e.buffer.write_string("null")
        return
    }
    let (m, _) = reflect::type_assert<encoding::TextMarshaler>(va)
    let (b, err) = m.marshal_text()
    if err != nil {
        e.error(&MarshalerError { type: v.type(), err: err, source_func: "MarshalText" })
    }
    e.buffer.write(append_string(e.buffer.available_buffer(), b, opts.escape_html))
}

function bool_encoder(mutable e: &EncodeState, v: reflect::Value, opts: EncOpts) {
    let mutable b = e.buffer.available_buffer()
    b = may_append_quote(b, opts.quoted)
    b = strconv::append_bool(b, v.bool())
    b = may_append_quote(b, opts.quoted)
    e.buffer.write(b)
}

function int_encoder(mutable e: &EncodeState, v: reflect::Value, opts: EncOpts) {
    let mutable b = e.buffer.available_buffer()
    b = may_append_quote(b, opts.quoted)
    b = strconv::append_int(b, v.int(), 10)
    b = may_append_quote(b, opts.quoted)
    e.buffer.write(b)
}

function uint_encoder(mutable e: &EncodeState, v: reflect::Value, opts: EncOpts) {
    let mutable b = e.buffer.available_buffer()
    b = may_append_quote(b, opts.quoted)
    b = strconv::append_uint(b, v.uint(), 10)
    b = may_append_quote(b, opts.quoted)
    e.buffer.write(b)
}

type FloatEncoder = integer

function (bits: FloatEncoder).encode(mutable e: &EncodeState, v: reflect::Value, opts: EncOpts) {
    let f = v.float()
    if math::is_inf(f, 0) or math::is_nan(f) {
        e.error(&UnsupportedValueError { value: v, str: strconv::format_float(f, 'g', -1, bits as integer) })
    }
    let mutable b = e.buffer.available_buffer()
    b = may_append_quote(b, opts.quoted)
    let abs = math::abs(f)
    let mutable fmt = 'f' as byte
    if abs != 0 {
        if (bits == 64 and (abs < 1e-6 or abs >= 1e21)) or (bits == 32 and (abs as float32 < 1e-6 or abs as float32 >= 1e21)) {
            fmt = 'e'
        }
    }
    b = strconv::append_float(b, f, fmt, -1, bits as integer)
    if fmt == 'e' {
        let n = b.length()
        if n >= 4 and b[n - 4] == 'e' and b[n - 3] == '-' and b[n - 2] == '0' {
            b[n - 2] = b[n - 1]
            b = b[..<n - 1]
        }
    }
    b = may_append_quote(b, opts.quoted)
    e.buffer.write(b)
}

let float32_encoder = (32 as FloatEncoder).encode

let float64_encoder = (64 as FloatEncoder).encode

function string_encoder(mutable e: &EncodeState, v: reflect::Value, opts: EncOpts) {
    if v.type() == number_type {
        let mutable num_str = v.string()
        if num_str == "" {
            num_str = "0"
        }
        if not is_valid_number(num_str) {
            e.error(fmt::errorf("json: invalid number literal %q", num_str))
        }
        let mutable b = e.buffer.available_buffer()
        b = may_append_quote(b, opts.quoted)
        b = b.extend(num_str)
        b = may_append_quote(b, opts.quoted)
        e.buffer.write(b)
        return
    }
    if opts.quoted {
        let b = append_string(nil, v.string(), opts.escape_html)
        e.buffer.write(append_string(e.buffer.available_buffer(), b, false))
    } else {
        e.buffer.write(append_string(e.buffer.available_buffer(), v.string(), opts.escape_html))
    }
}

function is_valid_number(mutable s: string) -> boolean {
    if s == "" {
        return false
    }
    if s[0] == '-' {
        s = s[1..]
        if s == "" {
            return false
        }
    }
    when {
        s[0] == '0' => {
            s = s[1..]
        }
        '1' <= s[0] and s[0] <= '9' => {
            s = s[1..]
            while s.length() > 0 and '0' <= s[0] and s[0] <= '9' {
                s = s[1..]
            }
        }
        _ => {
            return false
        }
    }
    if s.length() >= 2 and s[0] == '.' and '0' <= s[1] and s[1] <= '9' {
        s = s[2..]
        while s.length() > 0 and '0' <= s[0] and s[0] <= '9' {
            s = s[1..]
        }
    }
    if s.length() >= 2 and (s[0] == 'e' or s[0] == 'E') {
        s = s[1..]
        if s[0] == '+' or s[0] == '-' {
            s = s[1..]
            if s == "" {
                return false
            }
        }
        while s.length() > 0 and '0' <= s[0] and s[0] <= '9' {
            s = s[1..]
        }
    }
    return s == ""
}

function interface_encoder(mutable e: &EncodeState, v: reflect::Value, opts: EncOpts) {
    if v.is_nil() {
        e.buffer.write_string("null")
        return
    }
    e.reflect_value(v.elem(), opts)
}

function unsupported_type_encoder(mutable e: &EncodeState, v: reflect::Value, _: EncOpts) {
    e.error(&UnsupportedTypeError { type: v.type() })
}

struct StructEncoder {
    fields: StructFields,
}

struct StructFields {
    list: [Field],
    by_exact_name: {string: &Field},
    by_folded_name: {string: &Field},
}

function (mutable se: StructEncoder).encode(mutable e: &EncodeState, v: reflect::Value, mutable opts: EncOpts) {
    let mutable next = '{' as byte
    label 'field_loop:
    for i in 0..<se.fields.list.length() {
        let f = &se.fields.list[i]
        let mutable fv = v
        for i in f.index {
            if fv.kind() == reflect::POINTER {
                if fv.is_nil() {
                    continue 'field_loop
                }
                fv = fv.elem()
            }
            fv = fv.field(i)
        }
        if (f.omit_empty and is_empty_value(fv)) or (f.omit_zero and ((f.is_zero == nil and fv.is_zero()) or (f.is_zero != nil and f.is_zero(fv)))) {
            continue
        }
        e.buffer.write_byte(next)
        next = ','
        if opts.escape_html {
            e.buffer.write_string(f.name_esc_html)
        } else {
            e.buffer.write_string(f.name_non_esc)
        }
        opts.quoted = f.quoted
        f.encoder(e, fv, opts)
    }
    if next == '{' {
        e.buffer.write_string("{}")
    } else {
        e.buffer.write_byte('}')
    }
}

function new_struct_encoder(t: reflect::Type) -> EncoderFunc {
    let se = StructEncoder { fields: cached_type_fields(t) }
    return se.encode
}

struct MapEncoder {
    elem_enc: EncoderFunc,
}

function (me: MapEncoder).encode(mutable e: &EncodeState, v: reflect::Value, opts: EncOpts) {
    if v.is_nil() {
        e.buffer.write_string("null")
        return
    }
    {
        e.ptr_level += 1
        if e.ptr_level > START_DETECTING_CYCLES_AFTER {
            let ptr = v.unsafe_pointer()
            {
                let (_, ok) = e.ptr_seen[ptr]
                if ok {
                    e.error(&UnsupportedValueError { value: v, str: fmt::sprintf("encountered a cycle via %s", v.type()) })
                }
            }
            e.ptr_seen[ptr] = struct {}
            defer e.ptr_seen.remove(ptr)
        }
    }
    e.buffer.write_byte('{')
    let mutable sv = ([ReflectWithString])::with_length(v.len())
    let mutable mi = v.map_range()
    let mutable err: Error = nil
    {
        let mutable i = 0
        while mi.next() {
            {
                (sv[i].ks, err) = resolve_key_name(mi.key())
                if err != nil {
                    e.error(fmt::errorf("json: encoding error for type %q: %q", v.type().string(), err.error()))
                }
            }
            sv[i].v = mi.value()
            i += 1
        }
    }
    slices::sort_func(sv, function(i: ReflectWithString, j: ReflectWithString) -> integer {
        return strings::compare(i.ks, j.ks)
    })
    for (i, kv) in sv {
        if i > 0 {
            e.buffer.write_byte(',')
        }
        e.buffer.write(append_string(e.buffer.available_buffer(), kv.ks, opts.escape_html))
        e.buffer.write_byte(':')
        me.elem_enc(e, kv.v, opts)
    }
    e.buffer.write_byte('}')
    e.ptr_level -= 1
}

function new_map_encoder(t: reflect::Type) -> EncoderFunc {
    when t.key().kind() is {
        reflect::STRING | reflect::INT | reflect::INT8 | reflect::INT16 | reflect::INT32 | reflect::INT64 | reflect::UINT | reflect::UINT8 | reflect::UINT16 | reflect::UINT32 | reflect::UINT64 | reflect::UINTPTR => {
        }
        _ => {
            if not t.key().implements(text_marshaler_type) {
                return unsupported_type_encoder
            }
        }
    }
    let me = MapEncoder { elem_enc: type_encoder(t.elem()) }
    return me.encode
}

function encode_byte_slice(mutable e: &EncodeState, v: reflect::Value, _: EncOpts) {
    if v.is_nil() {
        e.buffer.write_string("null")
        return
    }
    let s = v.bytes()
    let mutable b = e.buffer.available_buffer()
    b = b.appending('"')
    b = base64::std_encoding.append_encode(b, s)
    b = b.appending('"')
    e.buffer.write(b)
}

// SliceEncoder just wraps an arrayEncoder, checking to make sure the value isn't nil.
struct SliceEncoder {
    array_enc: EncoderFunc,
}

function (se: SliceEncoder).encode(mutable e: &EncodeState, v: reflect::Value, opts: EncOpts) {
    if v.is_nil() {
        e.buffer.write_string("null")
        return
    }
    {
        e.ptr_level += 1
        if e.ptr_level > START_DETECTING_CYCLES_AFTER {
            let ptr = struct { ptr: any, len: integer } { ptr: v.unsafe_pointer(), len: v.len() }
            {
                let (_, ok) = e.ptr_seen[ptr]
                if ok {
                    e.error(&UnsupportedValueError { value: v, str: fmt::sprintf("encountered a cycle via %s", v.type()) })
                }
            }
            e.ptr_seen[ptr] = struct {}
            defer e.ptr_seen.remove(ptr)
        }
    }
    se.array_enc(e, v, opts)
    e.ptr_level -= 1
}

function new_slice_encoder(t: reflect::Type) -> EncoderFunc {
    if t.elem().kind() == reflect::UINT8 {
        let p = reflect::pointer_to(t.elem())
        if not p.implements(marshaler_type) and not p.implements(text_marshaler_type) {
            return encode_byte_slice
        }
    }
    let enc = SliceEncoder { array_enc: new_array_encoder(t) }
    return enc.encode
}

struct ArrayEncoder {
    elem_enc: EncoderFunc,
}

function (ae: ArrayEncoder).encode(mutable e: &EncodeState, v: reflect::Value, opts: EncOpts) {
    e.buffer.write_byte('[')
    let n = v.len()
    {
        let mutable i = 0
        while i < n {
            if i > 0 {
                e.buffer.write_byte(',')
            }
            ae.elem_enc(e, v.index(i), opts)
            i += 1
        }
    }
    e.buffer.write_byte(']')
}

function new_array_encoder(t: reflect::Type) -> EncoderFunc {
    let enc = ArrayEncoder { elem_enc: type_encoder(t.elem()) }
    return enc.encode
}

struct PtrEncoder {
    elem_enc: EncoderFunc,
}

function (pe: PtrEncoder).encode(mutable e: &EncodeState, v: reflect::Value, opts: EncOpts) {
    if v.is_nil() {
        e.buffer.write_string("null")
        return
    }
    {
        e.ptr_level += 1
        if e.ptr_level > START_DETECTING_CYCLES_AFTER {
            let ptr = v.interface()
            {
                let (_, ok) = e.ptr_seen[ptr]
                if ok {
                    e.error(&UnsupportedValueError { value: v, str: fmt::sprintf("encountered a cycle via %s", v.type()) })
                }
            }
            e.ptr_seen[ptr] = struct {}
            defer e.ptr_seen.remove(ptr)
        }
    }
    pe.elem_enc(e, v.elem(), opts)
    e.ptr_level -= 1
}

function new_ptr_encoder(t: reflect::Type) -> EncoderFunc {
    let enc = PtrEncoder { elem_enc: type_encoder(t.elem()) }
    return enc.encode
}

struct CondAddrEncoder {
    can_addr_enc: EncoderFunc,
    else_enc: EncoderFunc,
}

function (ce: CondAddrEncoder).encode(e: &EncodeState, v: reflect::Value, opts: EncOpts) {
    if v.can_addr() {
        ce.can_addr_enc(e, v, opts)
    } else {
        ce.else_enc(e, v, opts)
    }
}

// new_cond_addr_encoder returns an encoder that checks whether its value
// CanAddr and delegates to canAddrEnc if so, else to elseEnc.
function new_cond_addr_encoder(can_addr_enc: EncoderFunc, else_enc: EncoderFunc) -> EncoderFunc {
    let enc = CondAddrEncoder { can_addr_enc: can_addr_enc, else_enc: else_enc }
    return enc.encode
}

function is_valid_tag(s: string) -> boolean {
    if s == "" {
        return false
    }
    for c in s {
        when {
            strings::contains_rune("!#$%&()*+-./:;<=>?@[]^_{|}~ ", c) => {
            }
            not unicode::is_letter(c) and not unicode::is_digit(c) => {
                return false
            }
        }
    }
    return true
}

function type_by_index(mutable t: reflect::Type, index: [integer]) -> reflect::Type {
    for i in index {
        if t.kind() == reflect::POINTER {
            t = t.elem()
        }
        t = t.field(i).type
    }
    return t
}

struct ReflectWithString {
    v: reflect::Value,
    ks: string,
}

function resolve_key_name(k: reflect::Value) -> (string, Error) {
    if k.kind() == reflect::STRING {
        return (k.string(), nil)
    }
    {
        let (tm, ok) = reflect::type_assert<encoding::TextMarshaler>(k)
        if ok {
            if k.kind() == reflect::POINTER and k.is_nil() {
                return ("", nil)
            }
            let (buf, err) = tm.marshal_text()
            return (buf as string, err)
        }
    }
    when k.kind() is {
        reflect::INT | reflect::INT8 | reflect::INT16 | reflect::INT32 | reflect::INT64 => {
            return (strconv::format_int(k.int(), 10), nil)
        }
        reflect::UINT | reflect::UINT8 | reflect::UINT16 | reflect::UINT32 | reflect::UINT64 | reflect::UINTPTR => {
            return (strconv::format_uint(k.uint(), 10), nil)
        }
    }
    panic("unexpected map key type")
}

function append_string<Bytes: [byte] | string>(mutable dst: [byte], src: Bytes, escape_html: boolean) -> [byte] {
    dst = dst.appending('"')
    let mutable start = 0
    {
        let mutable i = 0
        while i < src.length() {
            {
                let b = src[i]
                if b < utf8::RUNE_SELF {
                    if html_safe_set[b] or (not escape_html and safe_set[b]) {
                        i += 1
                        continue
                    }
                    dst = dst.extend(src[start..<i])
                    when b is {
                        '\\' | '"' => {
                            dst = dst.appending_all(['\\', b])
                        }
                        '\b' => {
                            dst = dst.appending_all(['\\', 'b'])
                        }
                        '\f' => {
                            dst = dst.appending_all(['\\', 'f'])
                        }
                        '\n' => {
                            dst = dst.appending_all(['\\', 'n'])
                        }
                        '\r' => {
                            dst = dst.appending_all(['\\', 'r'])
                        }
                        '\t' => {
                            dst = dst.appending_all(['\\', 't'])
                        }
                        _ => {
                            dst = dst.appending_all(['\\', 'u', '0', '0', HEX[b >> 4], HEX[b & 0xF]])
                        }
                    }
                    i += 1
                    start = i
                    continue
                }
            }
            let n = min(src.length() - i, utf8::UTF_MAX)
            let (c, size) = utf8::decode_rune_in_string(src[i..<i + n] as string)
            if c == utf8::RUNE_ERROR and size == 1 {
                dst = dst.extend(src[start..<i])
                dst = dst.extend("\\ufffd")
                i += size
                start = i
                continue
            }
            if c == '\u2028' or c == '\u2029' {
                dst = dst.extend(src[start..<i])
                dst = dst.appending_all(['\\', 'u', '2', '0', '2', HEX[c & 0xF]])
                i += size
                start = i
                continue
            }
            i += size
        }
    }
    dst = dst.extend(src[start..])
    dst = dst.appending('"')
    return dst
}

// A field represents a single field found in a struct.
struct Field {
    name: string,
    name_bytes: [byte],
    name_non_esc: string,
    name_esc_html: string,
    tag: boolean,
    index: [integer],
    typ: reflect::Type,
    omit_empty: boolean,
    omit_zero: boolean,
    is_zero: (reflect::Value) -> boolean,
    quoted: boolean,
    encoder: EncoderFunc,
}

interface IsZeroer {
    function is_zero() -> boolean
}

let is_zeroer_type = reflect::type_for<IsZeroer>()

function type_fields(t: reflect::Type) -> StructFields {
    let mutable current: [Field] = []
    let mutable next: [Field] = [Field { typ: t }]
    let mutable count: {reflect::Type: integer} = nil
    let mutable next_count: {reflect::Type: integer} = nil
    let mutable visited = ({reflect::Type: boolean})::new()
    let mutable fields: [Field] = nil
    let mutable name_esc_buf: [byte] = nil
    while next.length() > 0 {
        (current, next) = (next, current[..<0])
        (count, next_count) = (next_count, ({reflect::Type: integer})::new())
        for f in current {
            if visited[f.typ] {
                continue
            }
            visited[f.typ] = true
            {
                let mutable i = 0
                while i < f.typ.num_field() {
                    let sf = f.typ.field(i)
                    if sf.anonymous {
                        let mutable t = sf.type
                        if t.kind() == reflect::POINTER {
                            t = t.elem()
                        }
                        if not sf.is_exported() and t.kind() != reflect::STRUCT {
                            i += 1
                            continue
                        }
                    } else if not sf.is_exported() {
                        i += 1
                        continue
                    }
                    let tag = sf.tag.get("json")
                    if tag == "-" {
                        i += 1
                        continue
                    }
                    let (mutable name, opts) = parse_tag(tag)
                    if not is_valid_tag(name) {
                        name = ""
                    }
                    let mutable index = ([integer])::with_length(f.index.length() + 1)
                    index.copy_from(f.index)
                    index[f.index.length()] = i
                    let mutable ft = sf.type
                    if ft.name() == "" and ft.kind() == reflect::POINTER {
                        ft = ft.elem()
                    }
                    let mutable quoted = false
                    if opts.contains("string") {
                        when ft.kind() is {
                            reflect::BOOL | reflect::INT | reflect::INT8 | reflect::INT16 | reflect::INT32 | reflect::INT64 | reflect::UINT | reflect::UINT8 | reflect::UINT16 | reflect::UINT32 | reflect::UINT64 | reflect::UINTPTR | reflect::FLOAT32 | reflect::FLOAT64 | reflect::STRING => {
                                quoted = true
                            }
                        }
                    }
                    if name != "" or not sf.anonymous or ft.kind() != reflect::STRUCT {
                        let tagged = name != ""
                        if name == "" {
                            name = sf.name
                        }
                        let mutable field = Field {
                            name: name,
                            tag: tagged,
                            index: index,
                            typ: ft,
                            omit_empty: opts.contains("omitempty"),
                            omit_zero: opts.contains("omitzero"),
                            quoted: quoted,
                        }
                        field.name_bytes = field.name as [byte]
                        name_esc_buf = append_html_escape(name_esc_buf[..<0], field.name_bytes)
                        field.name_esc_html = "\"" + (name_esc_buf as string) + "\":"
                        field.name_non_esc = "\"" + field.name + "\":"
                        if field.omit_zero {
                            let t = sf.type
                            when {
                                t.kind() == reflect::INTERFACE and t.implements(is_zeroer_type) => {
                                    field.is_zero = function(v: reflect::Value) -> boolean {
                                        return v.is_nil() or (v.elem().kind() == reflect::POINTER and v.elem().is_nil()) or (assert_as<IsZeroer>(v.interface())).is_zero()
                                    }
                                }
                                t.kind() == reflect::POINTER and t.implements(is_zeroer_type) => {
                                    field.is_zero = function(v: reflect::Value) -> boolean {
                                        return v.is_nil() or (assert_as<IsZeroer>(v.interface())).is_zero()
                                    }
                                }
                                t.implements(is_zeroer_type) => {
                                    field.is_zero = function(v: reflect::Value) -> boolean {
                                        return (assert_as<IsZeroer>(v.interface())).is_zero()
                                    }
                                }
                                reflect::pointer_to(t).implements(is_zeroer_type) => {
                                    field.is_zero = function(mutable v: reflect::Value) -> boolean {
                                        if not v.can_addr() {
                                            let v2 = reflect::new(v.type()).elem()
                                            v2.set(v)
                                            v = v2
                                        }
                                        return (assert_as<IsZeroer>(v.addr().interface())).is_zero()
                                    }
                                }
                            }
                        }
                        fields = fields.appending(field)
                        if count[f.typ] > 1 {
                            fields = fields.appending(fields[fields.length() - 1])
                        }
                        i += 1
                        continue
                    }
                    next_count[ft] += 1
                    if next_count[ft] == 1 {
                        next = next.appending(Field { name: ft.name(), index: index, typ: ft })
                    }
                    i += 1
                }
            }
        }
    }
    slices::sort_func(fields, function(a: Field, b: Field) -> integer {
        {
            let c = strings::compare(a.name, b.name)
            if c != 0 {
                return c
            }
        }
        {
            let c = cmp::compare(a.index.length(), b.index.length())
            if c != 0 {
                return c
            }
        }
        if a.tag != b.tag {
            if a.tag {
                return -1
            }
            return +1
        }
        return slices::compare(a.index, b.index)
    })
    let mutable out = fields[..<0]
    {
        let mutable advance = 0
        let mutable i = 0
        while i < fields.length() {
            let fi = fields[i]
            let name = fi.name
            {
                advance = 1
                while i + advance < fields.length() {
                    let fj = fields[i + advance]
                    if fj.name != name {
                        break
                    }
                    advance += 1
                }
            }
            if advance == 1 {
                out = out.appending(fi)
                i += advance
                continue
            }
            let (dominant, ok) = dominant_field(fields[i..<i + advance])
            if ok {
                out = out.appending(dominant)
            }
            i += advance
        }
    }
    fields = out
    slices::sort_func(fields, function(i: Field, j: Field) -> integer {
        return slices::compare(i.index, j.index)
    })
    for i in 0..<fields.length() {
        let mutable f = &fields[i]
        f.encoder = type_encoder(type_by_index(t, f.index))
    }
    let mutable exact_name_index = ({string: &Field})::with_capacity(fields.length())
    let mutable folded_name_index = ({string: &Field})::with_capacity(fields.length())
    for (i, field) in fields {
        exact_name_index[field.name] = &fields[i]
        {
            let (_, ok) = folded_name_index[fold_name(field.name_bytes) as string]
            if not ok {
                folded_name_index[fold_name(field.name_bytes) as string] = &fields[i]
            }
        }
    }
    return StructFields { list: fields, by_exact_name: exact_name_index, by_folded_name: folded_name_index }
}

// dominant_field looks through the fields, all of which are known to
// have the same name, to find the single field that dominates the
// others using Go's embedding rules, modified by the presence of
// JSON tags. If there are multiple top-level fields, the boolean
// will be false: This condition is an error in Go and we skip all
// the fields.
function dominant_field(fields: [Field]) -> (Field, boolean) {
    if fields.length() > 1 and fields[0].index.length() == fields[1].index.length() and fields[0].tag == fields[1].tag {
        return (Field {}, false)
    }
    return (fields[0], true)
}

let mutable field_cache: sync::Map

// cached_type_fields is like typeFields but uses a cache to avoid repeated work.
function cached_type_fields(t: reflect::Type) -> StructFields {
    {
        let (f, ok) = field_cache.load(t)
        if ok {
            return assert_as<StructFields>(f)
        }
    }
    let (f, _) = field_cache.load_or_store(t, type_fields(t))
    return assert_as<StructFields>(f)
}

function may_append_quote(mutable b: [byte], quoted: boolean) -> [byte] {
    if quoted {
        b = b.appending('"')
    }
    return b
}

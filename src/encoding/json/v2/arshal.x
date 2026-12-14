// Copyright 2020 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.
//go:build goexperiment.jsonv2

// Translated from go1.27.5 src/encoding/json/v2/arshal.go
module json

import bytes
import encoding
import errors
import io
import reflect
import sync
import time
import encoding.json.internal
import encoding.json.internal.jsonflags
import encoding.json.internal.jsonopts
import encoding.json.jsontext
import iter
import unsafe

// Once a JSON object has begun processing without duplicate name verification,
// it does not track the history of names that have been seen so far.
// Reject changing the setting for the current JSON object namespace,
// otherwise we would be operating with inconsistent state.
// Note that you can change the setting before processing the start
// of a different JSON object.
// TODO: We could loosen this restriction in certain conditions.
// If we are already checking for duplicate names,
// we can momentarily disable it for the next JSON object member name.
// However, if we are already NOT checking for duplicate names,
// we cannot momentarily enable it for the next JSON object member name
// since we already lack prior history of JSON object names.
let err_changing_duplicate_names = errors::new("cannot change duplicate name checks after a JSON object has already begun processing")

// The presence of invalid UTF-8 has an interesting intersection
// with checking for duplicate names. Due to the semantic of mangling
// invalid UTF-8 as the Unicode replacement character,
// two string keys in a Go map (both with invalid UTF-8)
// may encode as the same JSON string. Thus, we forbid changing of
// invalid UTF-8 checks in the current JSON object namespace.
let err_changing_invalid_utf8 = errors::new("cannot change UTF-8 checks after a JSON object has already begun processing")

// TODO(https://go.dev/issue/79559): Changing whitespace currently
// leads to strange effects and will need more careful adjustment.
// For now, we just report an error.
let err_changing_whitespace = errors::new("cannot change whitespace formatting within a MarshalEncode call")

// export_item exposes internal functionality of the "jsontext" package.
let export_item = jsontext::internal.export(&internal::allow_internal_use)

// marshal serializes a Go value as a [byte] according to the provided
// marshal and encode options (while ignoring unmarshal or decode options).
// It does not terminate the output with a newline.
// Type-specific marshal functions and methods take precedence
// over the default representation of a value.
// Functions or methods that operate on *T are only called when encoding
// a value of type T (by taking its address) or a non-nil value of *T.
// Marshal ensures that a value is always addressable
// (by copying the value if necessary) so that
// these functions and methods can be consistently called. For performance,
// it is recommended that Marshal be passed a non-nil pointer to the value.
// The input value is encoded as JSON according to the following rules:
// - If any type-specific functions in a `with_marshalers` option match
// the value type, then those functions are called to encode the value.
// If all applicable functions return `errors::err_unsupported`,
// then the value is encoded according to subsequent rules.
// - If the value type implements `MarshalerTo`,
// then the MarshalJSONTo method is called to encode the value.
// If the method returns `errors::err_unsupported`,
// then the input is encoded according to subsequent rules.
// - If the value type implements `Marshaler`,
// then the MarshalJSON method is called to encode the value.
// - If the value type implements `encoding::TextAppender`,
// then the AppendText method is called to encode the value and
// subsequently encode its result as a JSON string.
// - If the value type implements `encoding::TextMarshaler`,
// then the MarshalText method is called to encode the value and
// subsequently encode its result as a JSON string.
// - Otherwise, the value is encoded according to the value's type
// as described in detail below.
// Most Go types have a default JSON representation as follows:
// - A Go boolean is encoded as a JSON boolean (e.g., true or false).
// - A Go string is encoded as a JSON string.
// - A Go [byte] or [N]byte is encoded as a JSON string containing
// a binary value using Base 64 Encoding per RFC 4648, section 4.
// - A Go integer is encoded as a JSON number without fractions or exponents.
// If `stringify_numbers` is specified or encoding a JSON object name,
// then the JSON number is encoded within a JSON string.
// - A Go float is encoded as a JSON number.
// If `stringify_numbers` is specified or encoding a JSON object name,
// then the JSON number is encoded within a JSON string.
// Encoding a NaN or ±Inf results in a `SemanticError`.
// - A Go map is encoded as a JSON object, where each Go map key and value
// is recursively encoded as a name and value pair in the JSON object.
// The Go map key must encode as a JSON string, otherwise this results
// in a `SemanticError`. The Go map is traversed in a non-deterministic order.
// For deterministic encoding, consider using the `deterministic` option.
// By default, a nil map is encoded as an empty JSON object,
// unless the `format_nil_map_as_null` option is specified.
// - A Go struct is encoded as a JSON object.
// See the “JSON Representation of Go structs” section
// in the package-level documentation for more details.
// - A Go slice is encoded as a JSON array, where each Go slice element
// is recursively JSON-encoded as the elements of the JSON array.
// By default, a nil slice is encoded as an empty JSON array,
// unless the `format_nil_slice_as_null` option is specified.
// - A Go array is encoded as a JSON array, where each Go array element
// is recursively JSON-encoded as the elements of the JSON array.
// The JSON array length is always identical to the Go array length.
// - A Go pointer is encoded as a JSON null if nil, otherwise it is
// the recursively JSON-encoded representation of the underlying value.
// - A Go interface is encoded as a JSON null if nil, otherwise it is
// the recursively JSON-encoded representation of the underlying value.
// - A Go `time::Time` is encoded as a JSON string containing the timestamp
// formatted in RFC 3339 with nanosecond precision.
// - A Go `time::Duration` currently has no default representation and
// results in a `SemanticError`, unless the [encoding/json.FormatDurationAsNano]
// option is specified, in which case it is encoded as a JSON number
// without fractions or exponents, representing the duration in nanoseconds.
// - All other Go types (e.g., complex numbers, channels, and functions)
// have no default representation and result in a `SemanticError`.
// JSON cannot represent cyclic data structures and Marshal does not handle them.
export function marshal(in: any, opts: [Options]...) -> ([byte], Error) {
    let mutable err: Error = nil
    let enc = export_item.get_buffered_encoder(opts...)
    defer export_item.put_buffered_encoder(enc)
    let mutable xe = export_item.encoder(enc)
    xe.struct.flags.set(jsonflags::OMIT_TOP_LEVEL_NEWLINE | 1)
    err = marshal_encode_inner(enc, in, &xe.struct)
    if err != nil and xe.struct.flags.get(jsonflags::REPORT_ERRORS_WITH_LEGACY_SEMANTICS) {
        return (nil, internal::transform_marshal_error(in, err))
    }
    return (bytes::clone(xe.encode_buffer.buf), err)
}

// marshal_write serializes a Go value into an `io::Writer` according to the provided
// marshal and encode options (while ignoring unmarshal or decode options).
// It does not terminate the output with a newline.
// See `marshal` for details about the conversion of a Go value into JSON.
export function marshal_write(out: io::Writer, in: any, opts: [Options]...) -> Error {
    let mutable err: Error = nil
    let enc = export_item.get_streaming_encoder(out, opts...)
    defer export_item.put_streaming_encoder(enc)
    let mutable xe = export_item.encoder(enc)
    xe.struct.flags.set(jsonflags::OMIT_TOP_LEVEL_NEWLINE | 1)
    err = marshal_encode_inner(enc, in, &xe.struct)
    if err != nil and xe.struct.flags.get(jsonflags::REPORT_ERRORS_WITH_LEGACY_SEMANTICS) {
        return internal::transform_marshal_error(in, err)
    }
    return err
}

// marshal_encode serializes a Go value into an `jsontext::Encoder` according to
// the provided marshal or encode options (while ignoring unmarshal or decode options).
// The options provided take precedence over options already applied on
// the `jsontext::Encoder` and only apply for the duration of the marshal call.
// See `marshal` for details about the conversion of a Go value into JSON.
export function marshal_encode(out: &jsontext::Encoder, in: any, opts: [Options]...) -> Error {
    let mutable err: Error = nil
    let mutable xe = export_item.encoder(out)
    if opts.length() > 0 {
        let opts_original = xe.struct
        defer function() {
            xe.struct = opts_original
        }()
        xe.struct.join(opts...)
        if xe.state.tokens.last.need_object_name() {
            if opts_original.flags.get(jsonflags::ALLOW_DUPLICATE_NAMES) != xe.struct.flags.get(jsonflags::ALLOW_DUPLICATE_NAMES) {
                return new_marshal_error_before(out, reflect::type_of(in), err_changing_duplicate_names)
            }
            if opts_original.flags.get(jsonflags::ALLOW_INVALID_UTF8) != xe.struct.flags.get(jsonflags::ALLOW_INVALID_UTF8) {
                return new_marshal_error_before(out, reflect::type_of(in), err_changing_invalid_utf8)
            }
        }
        if xe.struct.flags.has(jsonflags::ANY_WHITESPACE) {
            if xe.struct.flags.get(jsonflags::MULTILINE) {
                xe.struct.initialize_multiline()
            }
            if jsonopts::changed_whitespace(opts_original, xe.struct) {
                return new_marshal_error_before(out, reflect::type_of(in), err_changing_whitespace)
            }
        }
    }
    err = marshal_encode_inner(out, in, &xe.struct)
    if err != nil and xe.struct.flags.get(jsonflags::REPORT_ERRORS_WITH_LEGACY_SEMANTICS) {
        return internal::transform_marshal_error(in, err)
    }
    return err
}

function marshal_encode_inner(mutable out: &jsontext::Encoder, in: any, mo: &jsonopts::Struct) -> Error {
    let mutable v = reflect::value_of(in)
    if not v.is_valid() or (v.kind() == reflect::POINTER and v.is_nil()) {
        return out.write_token(jsontext::null)
    }
    let force_addr = v.kind() != reflect::POINTER
    if force_addr {
        let v2 = reflect::new(v.type())
        v2.elem().set(v)
        v = v2
    }
    let va = AddressableValue { value: v.elem(), forced_addr: force_addr }
    let t = va.value.type()
    let mutable marshal = lookup_arshaler(t).marshal
    if mo.arshal_values.marshalers != nil {
        (marshal, _) = (assert_as<&Marshalers>(mo.arshal_values.marshalers)).lookup(marshal, t)
    }
    {
        let err = marshal(out, va, mo)
        if err != nil {
            if not mo.flags.get(jsonflags::ALLOW_DUPLICATE_NAMES) {
                export_item.encoder(out).state.tokens.invalidate_disabled_namespaces()
            }
            return err
        }
    }
    return nil
}

// unmarshal decodes a [byte] input into a Go value according to the provided
// unmarshal and decode options (while ignoring marshal or encode options).
// The input must be a single JSON value with optional whitespace interspersed.
// The output must be a non-nil pointer.
// Type-specific unmarshal functions and methods take precedence
// over the default representation of a value.
// Functions or methods that operate on *T are only called when decoding
// a value of type T (by taking its address) or a non-nil value of *T.
// Unmarshal ensures that a value is always addressable
// (by copying the value if necessary) so that
// these functions and methods can be consistently called.
// If a value must be shallow copied to call a pointer-receiver
// `Unmarshaler`, `UnmarshalerFrom`, or `encoding::TextUnmarshaler` method,
// then any mutations performed by the method are shallow copied back
// into the destination value.
// The input is decoded into the output according to the following rules:
// - If any type-specific functions in a `with_unmarshalers` option match
// the value type, then those functions are called to decode the JSON
// value. If all applicable functions return `errors::err_unsupported`,
// then the input is decoded according to subsequent rules.
// - If the value type implements `UnmarshalerFrom`,
// then the UnmarshalJSONFrom method is called to decode the JSON value.
// If the method returns `errors::err_unsupported`,
// then the input is decoded according to subsequent rules.
// - If the value type implements `Unmarshaler`,
// then the UnmarshalJSON method is called to decode the JSON value.
// - If the value type implements `encoding::TextUnmarshaler`,
// then the input is decoded as a JSON string and
// the UnmarshalText method is called with the decoded string value.
// This fails with a `SemanticError` if the input is not a JSON string.
// - Otherwise, the JSON value is decoded according to the value's type
// as described in detail below.
// Most Go types have a default JSON representation.
// A JSON null may be decoded into every supported Go value where
// it is equivalent to storing the zero value of the Go value.
// If the input JSON kind is not handled by the current Go value type,
// then this fails with a `SemanticError`. Unless otherwise specified,
// the decoded value replaces any pre-existing value.
// The representation of each type is as follows:
// - A Go boolean is decoded from a JSON boolean (e.g., true or false).
// - A Go string is decoded from a JSON string.
// - A Go [byte] or [N]byte is decoded from a JSON string containing
// a binary value using Base 64 Encoding per RFC 4648, section 4.
// When decoding into a non-nil [byte], the slice length is reset to zero
// and the decoded input is appended to it.
// When decoding into a [N]byte, the input must decode to exactly N bytes,
// otherwise it fails with a `SemanticError`.
// - A Go integer is decoded from a JSON number.
// It must be decoded from a JSON string containing a JSON number
// if `stringify_numbers` is specified or decoding a JSON object name.
// It fails with a `SemanticError` if the JSON number
// has a fractional or exponent component.
// It also fails if it overflows the representation of the Go integer type.
// - A Go float is decoded from a JSON number.
// It must be decoded from a JSON string containing a JSON number
// if `stringify_numbers` is specified or decoding a JSON object name.
// It fails if it overflows the representation of the Go float type.
// Since JSON lacks a native representation for a NaN or ±Inf,
// such values cannot be the result of decoding.
// - A Go map is decoded from a JSON object,
// where each JSON object name and value pair is recursively decoded
// as the Go map key and value. Maps are not cleared.
// If the Go map is nil, then a new map is allocated to decode into.
// If the decoded key matches an existing Go map entry, the entry value
// is reused by decoding the JSON object value into it.
// - A Go struct is decoded from a JSON object.
// See the “JSON Representation of Go structs” section
// in the package-level documentation for more details.
// - A Go slice is decoded from a JSON array, where each JSON element
// is recursively decoded and appended to the Go slice.
// Before appending into a Go slice, a new slice is allocated if it is nil,
// otherwise the slice length is reset to zero.
// - A Go array is decoded from a JSON array, where each JSON array element
// is recursively decoded as each corresponding Go array element.
// Each Go array element is zeroed before decoding into it.
// It fails with a `SemanticError` if the JSON array does not contain
// the exact same number of elements as the Go array.
// - A Go pointer is decoded based on the JSON kind and underlying Go type.
// If the input is a JSON null, then this stores a nil pointer.
// Otherwise, it allocates a new underlying value if the pointer is nil,
// and recursively JSON decodes into the underlying value.
// - A Go interface is decoded based on the JSON kind and underlying Go type.
// If the input is a JSON null, then this stores a nil interface value.
// Otherwise, a nil interface value of an empty interface type is initialized
// with a zero Go bool, string, float64, map[string]any, or []any if the
// input is a JSON boolean, string, number, object, or array, respectively.
// If the interface value is still nil, then this fails with a `SemanticError`
// since decoding could not determine an appropriate Go type to decode into.
// For example, unmarshaling into a nil io.Reader fails since
// there is no concrete type to populate the interface value with.
// Otherwise an underlying value exists and it recursively decodes
// the JSON input into it.
// - A Go `time::Time` is decoded from a JSON string containing the time
// formatted in RFC 3339 with nanosecond precision.
// - A Go `time::Duration` currently has no default representation and
// results in a `SemanticError`, unless the [encoding/json.FormatDurationAsNano]
// option is specified, in which case it is decoded as a JSON number
// without fractions or exponents, representing the duration in nanoseconds.
// - All other Go types (e.g., complex numbers, channels, and functions)
// have no default representation and result in a `SemanticError`.
// In general, unmarshaling follows merge semantics (similar to RFC 7396)
// where the decoded Go value replaces the destination value
// for any JSON kind other than an object.
// For JSON objects, the input object is merged into the destination value
// where matching object members recursively apply merge semantics.
export function unmarshal(in: [byte], out: any, opts: [Options]...) -> Error {
    let mutable err: Error = nil
    let dec = export_item.get_buffered_decoder(in, opts...)
    defer export_item.put_buffered_decoder(dec)
    let mutable xd = export_item.decoder(dec)
    err = unmarshal_decode_inner(dec, out, &xd.struct, true)
    if err != nil and xd.struct.flags.get(jsonflags::REPORT_ERRORS_WITH_LEGACY_SEMANTICS) {
        return internal::transform_unmarshal_error(out, err)
    }
    return err
}

// unmarshal_read deserializes a Go value from an `io::Reader` according to the
// provided unmarshal and decode options (while ignoring marshal or encode options).
// The input must be a single JSON value with optional whitespace interspersed.
// It consumes the entirety of `io::Reader` until `io::eof` is encountered,
// without reporting an error for EOF. The output must be a non-nil pointer.
// See `unmarshal` for details about the conversion of JSON into a Go value.
export function unmarshal_read(in: io::Reader, out: any, opts: [Options]...) -> Error {
    let mutable err: Error = nil
    let dec = export_item.get_streaming_decoder(in, opts...)
    defer export_item.put_streaming_decoder(dec)
    let mutable xd = export_item.decoder(dec)
    err = unmarshal_decode_inner(dec, out, &xd.struct, true)
    if err != nil and xd.struct.flags.get(jsonflags::REPORT_ERRORS_WITH_LEGACY_SEMANTICS) {
        return internal::transform_unmarshal_error(out, err)
    }
    return err
}

// unmarshal_decode deserializes a Go value from a `jsontext::Decoder` according to
// the provided unmarshal or decode options (while ignoring marshal or encode options).
// The options provided take precedence over options already applied on
// the `jsontext::Decoder` and only apply for the duration of the unmarshal call.
// The input may be a stream of zero or more JSON values.
// UnmarshalDecode unmarshals only the next JSON value in the stream.
// If there are no more top-level JSON values, it reports `io::eof`.
// The output must be a non-nil pointer.
// See `unmarshal` for details about the conversion of JSON into a Go value.
export function unmarshal_decode(in: &jsontext::Decoder, out: any, opts: [Options]...) -> Error {
    let mutable err: Error = nil
    let mutable xd = export_item.decoder(in)
    let had_prior_err = xd.has_prior_err
    defer function() {
        xd.has_prior_err = had_prior_err
    }()
    xd.has_prior_err = false
    if opts.length() > 0 {
        let opts_original = xd.struct
        defer function() {
            xd.struct = opts_original
        }()
        xd.struct.join(opts...)
        if xd.state.tokens.last.need_object_name() {
            if opts_original.flags.get(jsonflags::ALLOW_DUPLICATE_NAMES) != xd.struct.flags.get(jsonflags::ALLOW_DUPLICATE_NAMES) {
                return new_unmarshal_error_before(in, reflect::type_of(out), err_changing_duplicate_names)
            }
            if opts_original.flags.get(jsonflags::ALLOW_INVALID_UTF8) != xd.struct.flags.get(jsonflags::ALLOW_INVALID_UTF8) {
                return new_unmarshal_error_before(in, reflect::type_of(out), err_changing_invalid_utf8)
            }
        }
    }
    err = unmarshal_decode_inner(in, out, &xd.struct, false)
    if err != nil and xd.struct.flags.get(jsonflags::REPORT_ERRORS_WITH_LEGACY_SEMANTICS) {
        return internal::transform_unmarshal_error(out, err)
    }
    return err
}

function unmarshal_decode_inner(mutable in: &jsontext::Decoder, out: any, uo: &jsonopts::Struct, last: boolean) -> Error {
    let v = reflect::value_of(out)
    if v.kind() != reflect::POINTER or v.is_nil() {
        return &SemanticError { action: "unmarshal", go_type: reflect::type_of(out), err: internal::err_non_nil_reference }
    }
    let va = AddressableValue { value: v.elem(), forced_addr: false }
    let t = va.value.type()
    if uo.flags.get(jsonflags::REPORT_ERRORS_WITH_LEGACY_SEMANTICS) {
        {
            let err = export_item.decoder(in).check_next_value(last)
            if err != nil {
                if err == io::eof and last {
                    let offset = in.input_offset() + (in.unread_buffer().length() as int64)
                    return &jsontext::SyntacticError { byte_offset: offset, err: io::err_unexpected_eof }
                }
                return err
            }
        }
    }
    let mutable unmarshal = lookup_arshaler(t).unmarshal
    if uo.arshal_values.unmarshalers != nil {
        (unmarshal, _) = (assert_as<&Unmarshalers>(uo.arshal_values.unmarshalers)).lookup(unmarshal, t)
    }
    {
        let err = unmarshal(in, va, uo)
        if err != nil {
            if not uo.flags.get(jsonflags::ALLOW_DUPLICATE_NAMES) {
                export_item.decoder(in).state.tokens.invalidate_disabled_namespaces()
            }
            if err == io::eof and last {
                let offset = in.input_offset() + (in.unread_buffer().length() as int64)
                return &jsontext::SyntacticError { byte_offset: offset, err: io::err_unexpected_eof }
            }
            return err
        }
    }
    if last {
        return export_item.decoder(in).check_eof()
    }
    return nil
}

// AddressableValue is a reflect.Value that is guaranteed to be addressable
// such that calling the Addr and Set methods do not panic.
// There is no compile magic that enforces this property,
// but rather the need to construct this type makes it easier to examine each
// construction site to ensure that this property is upheld.
struct AddressableValue {
    export value: reflect::Value,
    forced_addr: boolean,
}

export function (self_recv: AddressableValue).addr() -> reflect::Value {
    return self_recv.value.addr()
}

export function (self_recv: AddressableValue).bool() -> boolean {
    return self_recv.value.bool()
}

export function (self_recv: AddressableValue).bytes() -> [byte] {
    return self_recv.value.bytes()
}

export function (self_recv: AddressableValue).call(in: [reflect::Value]) -> [reflect::Value] {
    return self_recv.value.call(in)
}

export function (self_recv: AddressableValue).call_slice(in: [reflect::Value]) -> [reflect::Value] {
    return self_recv.value.call_slice(in)
}

export function (self_recv: AddressableValue).can_addr() -> boolean {
    return self_recv.value.can_addr()
}

export function (self_recv: AddressableValue).can_complex() -> boolean {
    return self_recv.value.can_complex()
}

export function (self_recv: AddressableValue).can_convert(t: reflect::Type) -> boolean {
    return self_recv.value.can_convert(t)
}

export function (self_recv: AddressableValue).can_float() -> boolean {
    return self_recv.value.can_float()
}

export function (self_recv: AddressableValue).can_int() -> boolean {
    return self_recv.value.can_int()
}

export function (self_recv: AddressableValue).can_interface() -> boolean {
    return self_recv.value.can_interface()
}

export function (self_recv: AddressableValue).can_set() -> boolean {
    return self_recv.value.can_set()
}

export function (self_recv: AddressableValue).can_uint() -> boolean {
    return self_recv.value.can_uint()
}

export function (self_recv: AddressableValue).cap() -> integer {
    return self_recv.value.cap()
}

export function (self_recv: AddressableValue).clear() {
    self_recv.value.clear()
}

export function (self_recv: AddressableValue).close() {
    self_recv.value.close()
}

export function (self_recv: AddressableValue).comparable() -> boolean {
    return self_recv.value.comparable()
}

export function (self_recv: AddressableValue).complex() -> complex64 {
    return self_recv.value.complex()
}

export function (self_recv: AddressableValue).convert(t: reflect::Type) -> reflect::Value {
    return self_recv.value.convert(t)
}

export function (self_recv: AddressableValue).elem() -> reflect::Value {
    return self_recv.value.elem()
}

export function (self_recv: AddressableValue).equal(u: reflect::Value) -> boolean {
    return self_recv.value.equal(u)
}

export function (self_recv: AddressableValue).field(i: integer) -> reflect::Value {
    return self_recv.value.field(i)
}

export function (self_recv: AddressableValue).field_by_index_err(index: [integer]) -> (reflect::Value, Error) {
    return self_recv.value.field_by_index_err(index)
}

export function (self_recv: AddressableValue).field_by_name(name: string) -> reflect::Value {
    return self_recv.value.field_by_name(name)
}

export function (self_recv: AddressableValue).field_by_name_func(match: (string) -> boolean) -> reflect::Value {
    return self_recv.value.field_by_name_func(match)
}

export function (self_recv: AddressableValue).fields() -> iter::Seq2<reflect::StructField, reflect::Value> {
    return self_recv.value.fields()
}

export function (self_recv: AddressableValue).float() -> float {
    return self_recv.value.float()
}

export function (self_recv: AddressableValue).grow(n: integer) {
    self_recv.value.grow(n)
}

export function (self_recv: AddressableValue).index(i: integer) -> reflect::Value {
    return self_recv.value.index(i)
}

export function (self_recv: AddressableValue).int() -> int64 {
    return self_recv.value.int()
}

export function (self_recv: AddressableValue).interface() -> any {
    return self_recv.value.interface()
}

export function (self_recv: AddressableValue).interface_data() -> [uintptr; 2] {
    return self_recv.value.interface_data()
}

export function (self_recv: AddressableValue).is_nil() -> boolean {
    return self_recv.value.is_nil()
}

export function (self_recv: AddressableValue).is_valid() -> boolean {
    return self_recv.value.is_valid()
}

export function (self_recv: AddressableValue).is_zero() -> boolean {
    return self_recv.value.is_zero()
}

export function (self_recv: AddressableValue).kind() -> reflect::Kind {
    return self_recv.value.kind()
}

export function (self_recv: AddressableValue).len() -> integer {
    return self_recv.value.len()
}

export function (self_recv: AddressableValue).map_index(key: reflect::Value) -> reflect::Value {
    return self_recv.value.map_index(key)
}

export function (self_recv: AddressableValue).map_keys() -> [reflect::Value] {
    return self_recv.value.map_keys()
}

export function (self_recv: AddressableValue).map_range() -> &reflect::MapIter {
    return self_recv.value.map_range()
}

export function (self_recv: AddressableValue).method(i: integer) -> reflect::Value {
    return self_recv.value.method(i)
}

export function (self_recv: AddressableValue).method_by_name(name: string) -> reflect::Value {
    return self_recv.value.method_by_name(name)
}

export function (self_recv: AddressableValue).methods() -> iter::Seq2<reflect::Method, reflect::Value> {
    return self_recv.value.methods()
}

export function (self_recv: AddressableValue).num_field() -> integer {
    return self_recv.value.num_field()
}

export function (self_recv: AddressableValue).num_method() -> integer {
    return self_recv.value.num_method()
}

export function (self_recv: AddressableValue).overflow_complex(x: complex64) -> boolean {
    return self_recv.value.overflow_complex(x)
}

export function (self_recv: AddressableValue).overflow_float(x: float) -> boolean {
    return self_recv.value.overflow_float(x)
}

export function (self_recv: AddressableValue).overflow_int(x: int64) -> boolean {
    return self_recv.value.overflow_int(x)
}

export function (self_recv: AddressableValue).overflow_uint(x: uint64) -> boolean {
    return self_recv.value.overflow_uint(x)
}

export function (self_recv: AddressableValue).pointer() -> uintptr {
    return self_recv.value.pointer()
}

export function (self_recv: AddressableValue).recv() -> (reflect::Value, boolean) {
    return self_recv.value.recv()
}

export function (self_recv: AddressableValue).send(x: reflect::Value) {
    self_recv.value.send(x)
}

export function (self_recv: AddressableValue).seq() -> iter::Seq<reflect::Value> {
    return self_recv.value.seq()
}

export function (self_recv: AddressableValue).seq2() -> iter::Seq2<reflect::Value, reflect::Value> {
    return self_recv.value.seq2()
}

export function (self_recv: AddressableValue).set(x: reflect::Value) {
    self_recv.value.set(x)
}

export function (self_recv: AddressableValue).set_bool(x: boolean) {
    self_recv.value.set_bool(x)
}

export function (self_recv: AddressableValue).set_bytes(x: [byte]) {
    self_recv.value.set_bytes(x)
}

export function (self_recv: AddressableValue).set_cap(n: integer) {
    self_recv.value.set_cap(n)
}

export function (self_recv: AddressableValue).set_complex(x: complex64) {
    self_recv.value.set_complex(x)
}

export function (self_recv: AddressableValue).set_float(x: float) {
    self_recv.value.set_float(x)
}

export function (self_recv: AddressableValue).set_int(x: int64) {
    self_recv.value.set_int(x)
}

export function (self_recv: AddressableValue).set_iter_key(iter: &reflect::MapIter) {
    self_recv.value.set_iter_key(iter)
}

export function (self_recv: AddressableValue).set_iter_value(iter: &reflect::MapIter) {
    self_recv.value.set_iter_value(iter)
}

export function (self_recv: AddressableValue).set_len(n: integer) {
    self_recv.value.set_len(n)
}

export function (self_recv: AddressableValue).set_map_index(key: reflect::Value, elem: reflect::Value) {
    self_recv.value.set_map_index(key, elem)
}

export function (self_recv: AddressableValue).set_pointer(x: unsafe::Pointer) {
    self_recv.value.set_pointer(x)
}

export function (self_recv: AddressableValue).set_string(x: string) {
    self_recv.value.set_string(x)
}

export function (self_recv: AddressableValue).set_uint(x: uint64) {
    self_recv.value.set_uint(x)
}

export function (self_recv: AddressableValue).set_zero() {
    self_recv.value.set_zero()
}

export function (self_recv: AddressableValue).slice(i: integer, j: integer) -> reflect::Value {
    return self_recv.value.slice(i, j)
}

export function (self_recv: AddressableValue).slice3(i: integer, j: integer, k: integer) -> reflect::Value {
    return self_recv.value.slice3(i, j, k)
}

export function (self_recv: AddressableValue).string() -> string {
    return self_recv.value.string()
}

export function (self_recv: AddressableValue).try_recv() -> (reflect::Value, boolean) {
    return self_recv.value.try_recv()
}

export function (self_recv: AddressableValue).try_send(x: reflect::Value) -> boolean {
    return self_recv.value.try_send(x)
}

export function (self_recv: AddressableValue).type() -> reflect::Type {
    return self_recv.value.type()
}

export function (self_recv: AddressableValue).uint() -> uint64 {
    return self_recv.value.uint()
}

export function (self_recv: AddressableValue).unsafe_addr() -> uintptr {
    return self_recv.value.unsafe_addr()
}

export function (self_recv: AddressableValue).unsafe_pointer() -> unsafe::Pointer {
    return self_recv.value.unsafe_pointer()
}

// new_addressable_value constructs a new addressable value of type t.
function new_addressable_value(t: reflect::Type) -> AddressableValue {
    return AddressableValue { value: reflect::new(t).elem(), forced_addr: true }
}

alias Marshaler_inner = (&jsontext::Encoder, AddressableValue, &jsonopts::Struct) -> Error

alias Unmarshaler_inner = (&jsontext::Decoder, AddressableValue, &jsonopts::Struct) -> Error

struct Arshaler {
    marshal: Marshaler_inner,
    unmarshal: Unmarshaler_inner,
    non_default: boolean,
}

let mutable lookup_arshaler_cache = sync::Map {}

function lookup_arshaler(t: reflect::Type) -> &Arshaler {
    {
        let (v, ok) = lookup_arshaler_cache.load(t)
        if ok {
            return assert_as<&Arshaler>(v)
        }
    }
    let mutable fncs = make_default_arshaler(t)
    fncs = make_method_arshaler(fncs, t)
    fncs = make_time_arshaler(fncs, t)
    let (v, _) = lookup_arshaler_cache.load_or_store(t, fncs)
    return assert_as<&Arshaler>(v)
}

let mutable strings_pools = &sync::Pool { new: function() -> any {
    return &StringSlice::zero()
} }

type StringSlice = [string]

// get_strings returns a non-nil pointer to a slice with length n.
function get_strings(n: integer) -> &StringSlice {
    let mutable s = assert_as<&StringSlice>(strings_pools.get())
    if (*s).capacity() < n {
        *s = ([string])::with_length(n)
    }
    *s = (*s)[..<n]
    return s
}

function put_strings(mutable s: &StringSlice) {
    if (*s).capacity() > 1 << 10 {
        *s = nil
    }
    (*s).clear()
    strings_pools.put(s)
}

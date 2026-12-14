// Copyright 2020 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.
//go:build goexperiment.jsonv2

// Translated from go1.27.5 src/encoding/json/v2/arshal_default.go
module json

import bytes
import cmp
import encoding
import encoding.base32
import encoding.base64
import encoding.hex
import errors
import fmt
import math
import reflect
import slices
import strconv
import strings
import sync
import encoding.json.internal
import encoding.json.internal.jsonflags
import encoding.json.internal.jsonopts
import encoding.json.internal.jsonwire
import encoding.json.jsontext

// OPTIMIZE_COMMON specifies whether to use optimizations targeted for certain
// common patterns, rather than using the slower, but more general logic.
// All tests should pass regardless of whether this is true or not.
const OPTIMIZE_COMMON = true

// Most natural Go types that correspond with each JSON type.
let any_type = reflect::type_for<any>()

let bool_type = reflect::type_for<boolean>()

let string_type = reflect::type_for<string>()

let float64_type = reflect::type_for<float>()

let map_string_any_type = reflect::type_for<{string: any}>()

let slice_any_type = reflect::type_for<[any]>()

let bytes_type = reflect::type_for<[byte]>()

let empty_struct_type = reflect::type_for<struct {}>()

const START_DETECTING_CYCLES_AFTER = 1000

alias SeenPointers = {any: struct {}}

struct TypedPointer {
    typ: reflect::Type,
    ptr: any,
    len: integer,
}

// visit_pointer visits pointer p of type t, reporting an error if seen before.
// If successfully visited, then the caller must eventually call leave.
function visit_pointer(mutable m: &SeenPointers, v: reflect::Value, mo: &jsonopts::Struct) -> Error {
    let p = TypedPointer { typ: v.type(), ptr: v.unsafe_pointer(), len: slice_len(v) }
    {
        let (_, ok) = (*m)[p]
        if ok {
            if mo.flags.get(jsonflags::REPORT_ERRORS_WITH_LEGACY_SEMANTICS) {
                return &internal::ValueError { val: v.interface(), err: internal::err_cycle }
            }
            return internal::err_cycle
        }
    }
    if *m == nil {
        *m = SeenPointers::new()
    }
    (*m)[p] = struct {}
    return nil
}

function leave_pointer(m: &SeenPointers, v: reflect::Value) {
    let p = TypedPointer { typ: v.type(), ptr: v.unsafe_pointer(), len: slice_len(v) }
    (*m).remove(p)
}

function slice_len(v: reflect::Value) -> integer {
    if v.kind() == reflect::SLICE {
        return v.len()
    }
    return 0
}

function len64<Bytes: [byte] | string>(in: Bytes) -> int64 {
    return in.length() as int64
}

function make_default_arshaler(t: reflect::Type) -> &Arshaler {
    when t.kind() is {
        reflect::BOOL => {
            return make_bool_arshaler(t)
        }
        reflect::STRING => {
            return make_string_arshaler(t)
        }
        reflect::INT | reflect::INT8 | reflect::INT16 | reflect::INT32 | reflect::INT64 => {
            return make_int_arshaler(t)
        }
        reflect::UINT | reflect::UINT8 | reflect::UINT16 | reflect::UINT32 | reflect::UINT64 | reflect::UINTPTR => {
            return make_uint_arshaler(t)
        }
        reflect::FLOAT32 | reflect::FLOAT64 => {
            return make_float_arshaler(t)
        }
        reflect::MAP => {
            return make_map_arshaler(t)
        }
        reflect::STRUCT => {
            return make_struct_arshaler(t)
        }
        reflect::SLICE => {
            let fncs = make_slice_arshaler(t)
            if t.elem().kind() == reflect::UINT8 {
                return make_bytes_arshaler(t, fncs)
            }
            return fncs
        }
        reflect::ARRAY => {
            let fncs = make_array_arshaler(t)
            if t.elem().kind() == reflect::UINT8 {
                return make_bytes_arshaler(t, fncs)
            }
            return fncs
        }
        reflect::POINTER => {
            return make_pointer_arshaler(t)
        }
        reflect::INTERFACE => {
            return make_interface_arshaler(t)
        }
        _ => {
            return make_invalid_arshaler(t)
        }
    }
}

function make_bool_arshaler(t: reflect::Type) -> &Arshaler {
    let mutable fncs = Arshaler {}
    fncs.marshal = function(mutable enc: &jsontext::Encoder, va: AddressableValue, mo: &jsonopts::Struct) -> Error {
        let mutable xe = export_item.encoder(enc)
        let mutable stringify: boolean = false
        if mo.flags.has(jsonflags::TAG_FLAGS) {
            stringify = mo.flags.get(jsonflags::STRING_TAG) and mo.flags.get(jsonflags::STRINGIFY_WITH_LEGACY_SEMANTICS)
            if mo.flags.get(jsonflags::STRING_TAG) and not mo.flags.get(jsonflags::STRINGIFY_WITH_LEGACY_SEMANTICS | jsonflags::REPORT_ERRORS_WITH_LEGACY_SEMANTICS) {
                return new_marshal_error_before(enc, t, err_invalid_string_tag)
            }
            if mo.flags.has(jsonflags::FORMAT_TAG) {
                return new_invalid_format_error(enc, t)
            }
        }
        if OPTIMIZE_COMMON and not mo.flags.get(jsonflags::ANY_WHITESPACE) and not stringify and not xe.state.tokens.last.need_object_name() {
            xe.encode_buffer.buf = strconv::append_bool(xe.state.tokens.may_append_delim(xe.encode_buffer.buf, 't'), va.value.bool())
            xe.state.tokens.last.increment()
            if xe.need_flush() {
                return xe.flush()
            }
            return nil
        }
        if stringify {
            if va.value.bool() {
                return enc.write_token(jsontext::string_val("true"))
            } else {
                return enc.write_token(jsontext::string_val("false"))
            }
        }
        return enc.write_token(jsontext::bool_val(va.value.bool()))
    }
    fncs.unmarshal = function(mutable dec: &jsontext::Decoder, va: AddressableValue, uo: &jsonopts::Struct) -> Error {
        let mutable stringify: boolean = false
        if uo.flags.has(jsonflags::TAG_FLAGS) {
            stringify = uo.flags.get(jsonflags::STRING_TAG) and uo.flags.get(jsonflags::STRINGIFY_WITH_LEGACY_SEMANTICS)
            if uo.flags.get(jsonflags::STRING_TAG) and not uo.flags.get(jsonflags::STRINGIFY_WITH_LEGACY_SEMANTICS | jsonflags::REPORT_ERRORS_WITH_LEGACY_SEMANTICS) {
                return new_unmarshal_error_before_with_skipping(dec, t, err_invalid_string_tag)
            }
            if uo.flags.has(jsonflags::FORMAT_TAG) {
                return new_invalid_format_error(dec, t)
            }
        }
        let (tok, err) = dec.read_token()
        if err != nil {
            return err
        }
        let k = tok.kind()
        when k is {
            'n' => {
                if not uo.flags.get(jsonflags::MERGE_WITH_LEGACY_SEMANTICS) {
                    va.value.set_bool(false)
                }
                return nil
            }
            't' | 'f' => {
                if not stringify {
                    va.value.set_bool(tok.bool())
                    return nil
                }
            }
            '"' => {
                if stringify {
                    when tok.string() is {
                        "true" => {
                            va.value.set_bool(true)
                        }
                        "false" => {
                            va.value.set_bool(false)
                        }
                        _ => {
                            if uo.flags.get(jsonflags::STRINGIFY_WITH_LEGACY_SEMANTICS) and tok.string() == "null" {
                                if not uo.flags.get(jsonflags::MERGE_WITH_LEGACY_SEMANTICS) {
                                    va.value.set_bool(false)
                                }
                                return nil
                            }
                            return new_unmarshal_error_after_with_value(dec, t, strconv::err_syntax)
                        }
                    }
                    return nil
                }
            }
        }
        return new_unmarshal_error_after_with_skipping(dec, t, nil)
    }
    return &fncs
}

function make_string_arshaler(t: reflect::Type) -> &Arshaler {
    let mutable fncs = Arshaler {}
    fncs.marshal = function(mutable enc: &jsontext::Encoder, va: AddressableValue, mutable mo: &jsonopts::Struct) -> Error {
        let mutable xe = export_item.encoder(enc)
        let mutable stringify: boolean = false
        if mo.flags.has(jsonflags::TAG_FLAGS) {
            stringify = mo.flags.get(jsonflags::STRING_TAG) and mo.flags.get(jsonflags::STRINGIFY_WITH_LEGACY_SEMANTICS)
            if mo.flags.get(jsonflags::STRING_TAG) and not mo.flags.get(jsonflags::STRINGIFY_WITH_LEGACY_SEMANTICS | jsonflags::REPORT_ERRORS_WITH_LEGACY_SEMANTICS) {
                return new_marshal_error_before(enc, t, err_invalid_string_tag)
            }
            if mo.flags.has(jsonflags::FORMAT_TAG) {
                return new_invalid_format_error(enc, t)
            }
        }
        let s = va.value.string()
        if OPTIMIZE_COMMON and not mo.flags.get(jsonflags::ANY_WHITESPACE) and not stringify and not xe.state.tokens.last.need_object_name() {
            let mutable b = xe.encode_buffer.buf
            b = xe.state.tokens.may_append_delim(b, '"')
            let mutable err: Error = nil
            (b, err) = jsonwire::append_quote(b, s as [byte], &mo.flags)
            if err == nil {
                xe.encode_buffer.buf = b
                xe.state.tokens.last.increment()
                if xe.need_flush() {
                    return xe.flush()
                }
                return nil
            }
        }
        if stringify {
            let (b, mutable err) = jsonwire::append_quote(nil, s as [byte], &mo.flags)
            if err != nil {
                return new_marshal_error_before(enc, t, &jsontext::SyntacticError { err: err })
            }
            let mutable q: [byte] = nil
            (q, err) = jsontext::append_quote(nil, b)
            if err != nil {
                panic("BUG: second AppendQuote should never fail: " + err.error())
            }
            return enc.write_value(q)
        }
        return enc.write_token(jsontext::string_val(s))
    }
    fncs.unmarshal = function(dec: &jsontext::Decoder, va: AddressableValue, uo: &jsonopts::Struct) -> Error {
        let mutable xd = export_item.decoder(dec)
        let mutable stringify: boolean = false
        if uo.flags.has(jsonflags::TAG_FLAGS) {
            stringify = uo.flags.get(jsonflags::STRING_TAG) and uo.flags.get(jsonflags::STRINGIFY_WITH_LEGACY_SEMANTICS)
            if uo.flags.get(jsonflags::STRING_TAG) and not uo.flags.get(jsonflags::STRINGIFY_WITH_LEGACY_SEMANTICS | jsonflags::REPORT_ERRORS_WITH_LEGACY_SEMANTICS) {
                return new_unmarshal_error_before_with_skipping(dec, t, err_invalid_string_tag)
            }
            if uo.flags.has(jsonflags::FORMAT_TAG) {
                return new_invalid_format_error(dec, t)
            }
        }
        let mutable flags: jsonwire::ValueFlags = 0
        let (mutable val, mutable err) = xd.read_value(&flags)
        if err != nil {
            return err
        }
        let k = val.kind()
        when k is {
            'n' => {
                if not uo.flags.get(jsonflags::MERGE_WITH_LEGACY_SEMANTICS) {
                    va.value.set_string("")
                }
                return nil
            }
            '"' => {
                val = jsonwire::unquote_may_copy(val, flags.is_verbatim())
                if stringify {
                    if val as string == "null" {
                        if not uo.flags.get(jsonflags::MERGE_WITH_LEGACY_SEMANTICS) {
                            va.value.set_string("")
                        }
                        return nil
                    }
                    (val, err) = jsontext::append_unquote(nil, val)
                    if err != nil {
                        return new_unmarshal_error_after(dec, t, err)
                    }
                }
                if xd.string_cache == nil {
                    xd.string_cache = &StringCache::zero()
                }
                let str = make_string(xd.string_cache, val)
                va.value.set_string(str)
                return nil
            }
        }
        return new_unmarshal_error_after(dec, t, nil)
    }
    return &fncs
}

let append_encode_base16 = hex::append_encode

let append_encode_base32 = base32::std_encoding.append_encode

let append_encode_base32_hex = base32::hex_encoding.append_encode

let append_encode_base64 = base64::std_encoding.append_encode

let append_encode_base64_url = base64::url_encoding.append_encode

let encoded_len_base16 = hex::encoded_len

let encoded_len_base32 = base32::std_encoding.encoded_len

let encoded_len_base32_hex = base32::hex_encoding.encoded_len

let encoded_len_base64 = base64::std_encoding.encoded_len

let encoded_len_base64_url = base64::url_encoding.encoded_len

let append_decode_base16 = hex::append_decode

let append_decode_base32 = base32::std_encoding.append_decode

let append_decode_base32_hex = base32::hex_encoding.append_decode

let append_decode_base64 = base64::std_encoding.append_decode

let append_decode_base64_url = base64::url_encoding.append_decode

function make_bytes_arshaler(t: reflect::Type, mutable fncs: &Arshaler) -> &Arshaler {
    let marshal_array = fncs.marshal
    let is_named_byte = t.elem().pkg_path() != ""
    let has_marshaler = implements_any(t.elem(), all_marshaler_types...)
    fncs.marshal = function(mutable enc: &jsontext::Encoder, va: AddressableValue, mutable mo: &jsonopts::Struct) -> Error {
        if not mo.flags.get(jsonflags::FORMAT_BYTES_WITH_LEGACY_SEMANTICS) and is_named_byte {
            return marshal_array(enc, va, mo)
        }
        let mutable xe = export_item.encoder(enc)
        let mutable append_encode = append_encode_base64
        if mo.flags.has(jsonflags::TAG_FLAGS | jsonflags::FORMAT_BYTE_ARRAY_AS_ARRAY | jsonflags::FORMAT_BYTES_WITH_LEGACY_SEMANTICS | jsonflags::FORMAT_NIL_SLICE_AS_NULL) {
            when {
                mo.flags.get(jsonflags::STRING_TAG) and not mo.flags.get(jsonflags::REPORT_ERRORS_WITH_LEGACY_SEMANTICS) => {
                    return new_marshal_error_before(enc, t, err_invalid_string_tag)
                }
                mo.flags.has(jsonflags::FORMAT_TAG) => {
                    when mo.arshal_values.format is {
                        "base64" => {
                            append_encode = append_encode_base64
                        }
                        "base64url" => {
                            append_encode = append_encode_base64_url
                        }
                        "base32" => {
                            append_encode = append_encode_base32
                        }
                        "base32hex" => {
                            append_encode = append_encode_base32_hex
                        }
                        "base16" | "hex" => {
                            append_encode = append_encode_base16
                        }
                        "array" => {
                            mo.flags.clear(jsonflags::FORMAT_TAG)
                            return marshal_array(enc, va, mo)
                        }
                        _ => {
                            return new_invalid_format_error(enc, t)
                        }
                    }
                }
                mo.flags.get(jsonflags::FORMAT_BYTE_ARRAY_AS_ARRAY) and va.value.kind() == reflect::ARRAY => {
                    return marshal_array(enc, va, mo)
                }
                mo.flags.get(jsonflags::FORMAT_BYTES_WITH_LEGACY_SEMANTICS) and has_marshaler => {
                    return marshal_array(enc, va, mo)
                }
            }
            if mo.flags.get(jsonflags::FORMAT_NIL_SLICE_AS_NULL) and va.value.kind() == reflect::SLICE and va.value.is_nil() {
                return enc.write_token(jsontext::null)
            }
        }
        return xe.append_raw('"', true, function(b: [byte]) -> ([byte], Error) {
            return (append_encode(b, va.value.bytes()), nil)
        })
    }
    let unmarshal_array = fncs.unmarshal
    fncs.unmarshal = function(mutable dec: &jsontext::Decoder, va: AddressableValue, mutable uo: &jsonopts::Struct) -> Error {
        if not uo.flags.get(jsonflags::FORMAT_BYTES_WITH_LEGACY_SEMANTICS) and is_named_byte {
            return unmarshal_array(dec, va, uo)
        }
        let mutable xd = export_item.decoder(dec)
        let mutable append_decode = append_decode_base64
        let mutable encoded_len = encoded_len_base64
        if uo.flags.has(jsonflags::TAG_FLAGS | jsonflags::FORMAT_BYTE_ARRAY_AS_ARRAY | jsonflags::FORMAT_BYTES_WITH_LEGACY_SEMANTICS) {
            when {
                uo.flags.get(jsonflags::STRING_TAG) and not uo.flags.get(jsonflags::REPORT_ERRORS_WITH_LEGACY_SEMANTICS) => {
                    return new_unmarshal_error_before_with_skipping(dec, t, err_invalid_string_tag)
                }
                uo.flags.has(jsonflags::FORMAT_TAG) => {
                    when uo.arshal_values.format is {
                        "base64" => {
                            (append_decode, encoded_len) = (append_decode_base64, encoded_len_base64)
                        }
                        "base64url" => {
                            (append_decode, encoded_len) = (append_decode_base64_url, encoded_len_base64_url)
                        }
                        "base32" => {
                            (append_decode, encoded_len) = (append_decode_base32, encoded_len_base32)
                        }
                        "base32hex" => {
                            (append_decode, encoded_len) = (append_decode_base32_hex, encoded_len_base32_hex)
                        }
                        "base16" | "hex" => {
                            (append_decode, encoded_len) = (append_decode_base16, encoded_len_base16)
                        }
                        "array" => {
                            uo.flags.clear(jsonflags::FORMAT_TAG)
                            return unmarshal_array(dec, va, uo)
                        }
                        _ => {
                            return new_invalid_format_error(dec, t)
                        }
                    }
                }
                uo.flags.get(jsonflags::FORMAT_BYTE_ARRAY_AS_ARRAY) and va.value.kind() == reflect::ARRAY => {
                    return unmarshal_array(dec, va, uo)
                }
                uo.flags.get(jsonflags::FORMAT_BYTES_WITH_LEGACY_SEMANTICS) and dec.peek_kind() == '[' => {
                    return unmarshal_array(dec, va, uo)
                }
            }
        }
        let mutable flags: jsonwire::ValueFlags = 0
        let (mutable val, err) = xd.read_value(&flags)
        if err != nil {
            return err
        }
        let k = val.kind()
        when k is {
            'n' => {
                if not uo.flags.get(jsonflags::MERGE_WITH_LEGACY_SEMANTICS) or va.value.kind() != reflect::ARRAY {
                    va.value.set_zero()
                }
                return nil
            }
            '"' => {
                val = jsonwire::unquote_may_copy(val, flags.is_verbatim())
                let (mutable b, err) = append_decode(va.value.bytes()[..<0], val)
                if err != nil {
                    return new_unmarshal_error_after(dec, t, err)
                }
                if val.length() != encoded_len(b.length()) and not uo.flags.get(jsonflags::PARSE_BYTES_WITH_LOOSE_RFC4648) {
                    let i = bytes::index_any(val, "\r\n")
                    let err = fmt::errorf("illegal character %s at offset %d", jsonwire::quote_rune(val[i..]), i)
                    return new_unmarshal_error_after(dec, t, err)
                }
                if va.value.kind() == reflect::ARRAY {
                    let dst = va.value.bytes()
                    dst[dst.copy_from(b)..].clear()
                    if b.length() != dst.length() and not uo.flags.get(jsonflags::UNMARSHAL_ARRAY_FROM_ANY_LENGTH) {
                        let err = fmt::errorf("decoded length of %d mismatches array length of %d", b.length(), dst.length())
                        return new_unmarshal_error_after(dec, t, err)
                    }
                } else {
                    if b == nil {
                        b = []
                    }
                    va.value.set_bytes(b)
                }
                return nil
            }
        }
        return new_unmarshal_error_after(dec, t, nil)
    }
    return fncs
}

function make_int_arshaler(t: reflect::Type) -> &Arshaler {
    let mutable fncs = Arshaler {}
    let bits = t.bits()
    fncs.marshal = function(enc: &jsontext::Encoder, va: AddressableValue, mo: &jsonopts::Struct) -> Error {
        let mutable xe = export_item.encoder(enc)
        let stringify = xe.state.tokens.last.need_object_name() or mo.flags.get(jsonflags::STRINGIFY_NUMBERS | jsonflags::STRING_TAG)
        if mo.flags.has(jsonflags::FORMAT_TAG) {
            return new_invalid_format_error(enc, t)
        }
        if OPTIMIZE_COMMON and not mo.flags.get(jsonflags::ANY_WHITESPACE) and not stringify {
            xe.encode_buffer.buf = strconv::append_int(xe.state.tokens.may_append_delim(xe.encode_buffer.buf, '0'), va.value.int(), 10)
            xe.state.tokens.last.increment()
            if xe.need_flush() {
                return xe.flush()
            }
            return nil
        }
        let k = string_or_number_kind(stringify)
        return xe.append_raw(k, true, function(b: [byte]) -> ([byte], Error) {
            return (strconv::append_int(b, va.value.int(), 10), nil)
        })
    }
    fncs.unmarshal = function(dec: &jsontext::Decoder, va: AddressableValue, uo: &jsonopts::Struct) -> Error {
        let mutable xd = export_item.decoder(dec)
        let stringify = xd.state.tokens.last.need_object_name() or uo.flags.get(jsonflags::STRINGIFY_NUMBERS | jsonflags::STRING_TAG)
        if uo.flags.has(jsonflags::FORMAT_TAG) {
            return new_invalid_format_error(dec, t)
        }
        let mutable flags: jsonwire::ValueFlags = 0
        let (mutable val, err) = xd.read_value(&flags)
        if err != nil {
            return err
        }
        let k = val.kind()
        when k is {
            'n' => {
                if not uo.flags.get(jsonflags::MERGE_WITH_LEGACY_SEMANTICS) {
                    va.value.set_int(0)
                }
                return nil
            }
            '"' => {
                if not stringify {
                    break
                }
                val = jsonwire::unquote_may_copy(val, flags.is_verbatim())
                if uo.flags.get(jsonflags::STRINGIFY_WITH_LEGACY_SEMANTICS) {
                    let (n, err) = strconv::parse_int(val as string, 10, bits)
                    if err != nil {
                        if val as string == "null" {
                            if not uo.flags.get(jsonflags::MERGE_WITH_LEGACY_SEMANTICS) {
                                va.value.set_int(0)
                            }
                            return nil
                        }
                        return new_unmarshal_error_after_with_value(dec, t, errors::unwrap(err))
                    }
                    va.value.set_int(n)
                    return nil
                }
                {
                    if stringify and k == '0' {
                        break
                    }
                    let mutable neg_offset: integer = 0
                    let neg = val.length() > 0 and val[0] == '-'
                    if neg {
                        neg_offset = 1
                    }
                    let (n, ok) = jsonwire::parse_uint(val[neg_offset..])
                    let max_int = (1 as uint64) << (bits - 1)
                    let mutable overflow = (neg and n > max_int) or (not neg and n > max_int - 1)
                    if not ok {
                        if n != math::MAX_UINT64 {
                            return new_unmarshal_error_after_with_value(dec, t, strconv::err_syntax)
                        }
                        overflow = true
                    }
                    if overflow {
                        return new_unmarshal_error_after_with_value(dec, t, strconv::err_range)
                    }
                    if neg {
                        va.value.set_int((-n) as int64)
                    } else {
                        va.value.set_int((+n) as int64)
                    }
                    return nil
                }
            }
            '0' => {
                if stringify and k == '0' {
                    break
                }
                let mutable neg_offset: integer = 0
                let neg = val.length() > 0 and val[0] == '-'
                if neg {
                    neg_offset = 1
                }
                let (n, ok) = jsonwire::parse_uint(val[neg_offset..])
                let max_int = (1 as uint64) << (bits - 1)
                let mutable overflow = (neg and n > max_int) or (not neg and n > max_int - 1)
                if not ok {
                    if n != math::MAX_UINT64 {
                        return new_unmarshal_error_after_with_value(dec, t, strconv::err_syntax)
                    }
                    overflow = true
                }
                if overflow {
                    return new_unmarshal_error_after_with_value(dec, t, strconv::err_range)
                }
                if neg {
                    va.value.set_int((-n) as int64)
                } else {
                    va.value.set_int((+n) as int64)
                }
                return nil
            }
        }
        return new_unmarshal_error_after(dec, t, nil)
    }
    return &fncs
}

function make_uint_arshaler(t: reflect::Type) -> &Arshaler {
    let mutable fncs = Arshaler {}
    let bits = t.bits()
    fncs.marshal = function(enc: &jsontext::Encoder, va: AddressableValue, mo: &jsonopts::Struct) -> Error {
        let mutable xe = export_item.encoder(enc)
        let stringify = xe.state.tokens.last.need_object_name() or mo.flags.get(jsonflags::STRINGIFY_NUMBERS | jsonflags::STRING_TAG)
        if mo.flags.has(jsonflags::FORMAT_TAG) {
            return new_invalid_format_error(enc, t)
        }
        if OPTIMIZE_COMMON and not mo.flags.get(jsonflags::ANY_WHITESPACE) and not stringify {
            xe.encode_buffer.buf = strconv::append_uint(xe.state.tokens.may_append_delim(xe.encode_buffer.buf, '0'), va.value.uint(), 10)
            xe.state.tokens.last.increment()
            if xe.need_flush() {
                return xe.flush()
            }
            return nil
        }
        let k = string_or_number_kind(stringify)
        return xe.append_raw(k, true, function(b: [byte]) -> ([byte], Error) {
            return (strconv::append_uint(b, va.value.uint(), 10), nil)
        })
    }
    fncs.unmarshal = function(dec: &jsontext::Decoder, va: AddressableValue, uo: &jsonopts::Struct) -> Error {
        let mutable xd = export_item.decoder(dec)
        let stringify = xd.state.tokens.last.need_object_name() or uo.flags.get(jsonflags::STRINGIFY_NUMBERS | jsonflags::STRING_TAG)
        if uo.flags.has(jsonflags::FORMAT_TAG) {
            return new_invalid_format_error(dec, t)
        }
        let mutable flags: jsonwire::ValueFlags = 0
        let (mutable val, err) = xd.read_value(&flags)
        if err != nil {
            return err
        }
        let k = val.kind()
        when k is {
            'n' => {
                if not uo.flags.get(jsonflags::MERGE_WITH_LEGACY_SEMANTICS) {
                    va.value.set_uint(0)
                }
                return nil
            }
            '"' => {
                if not stringify {
                    break
                }
                val = jsonwire::unquote_may_copy(val, flags.is_verbatim())
                if uo.flags.get(jsonflags::STRINGIFY_WITH_LEGACY_SEMANTICS) {
                    let (n, err) = strconv::parse_uint(val as string, 10, bits)
                    if err != nil {
                        if val as string == "null" {
                            if not uo.flags.get(jsonflags::MERGE_WITH_LEGACY_SEMANTICS) {
                                va.value.set_uint(0)
                            }
                            return nil
                        }
                        return new_unmarshal_error_after_with_value(dec, t, errors::unwrap(err))
                    }
                    va.value.set_uint(n)
                    return nil
                }
                {
                    if stringify and k == '0' {
                        break
                    }
                    let (n, ok) = jsonwire::parse_uint(val)
                    let max_uint = (1 as uint64) << bits
                    let mutable overflow = n > max_uint - 1
                    if not ok {
                        if n != math::MAX_UINT64 {
                            return new_unmarshal_error_after_with_value(dec, t, strconv::err_syntax)
                        }
                        overflow = true
                    }
                    if overflow {
                        return new_unmarshal_error_after_with_value(dec, t, strconv::err_range)
                    }
                    va.value.set_uint(n)
                    return nil
                }
            }
            '0' => {
                if stringify and k == '0' {
                    break
                }
                let (n, ok) = jsonwire::parse_uint(val)
                let max_uint = (1 as uint64) << bits
                let mutable overflow = n > max_uint - 1
                if not ok {
                    if n != math::MAX_UINT64 {
                        return new_unmarshal_error_after_with_value(dec, t, strconv::err_syntax)
                    }
                    overflow = true
                }
                if overflow {
                    return new_unmarshal_error_after_with_value(dec, t, strconv::err_range)
                }
                va.value.set_uint(n)
                return nil
            }
        }
        return new_unmarshal_error_after(dec, t, nil)
    }
    return &fncs
}

function make_float_arshaler(t: reflect::Type) -> &Arshaler {
    let mutable fncs = Arshaler {}
    let bits = t.bits()
    fncs.marshal = function(mutable enc: &jsontext::Encoder, va: AddressableValue, mo: &jsonopts::Struct) -> Error {
        let mutable xe = export_item.encoder(enc)
        let stringify = xe.state.tokens.last.need_object_name() or mo.flags.get(jsonflags::STRINGIFY_NUMBERS | jsonflags::STRING_TAG)
        let mutable allow_non_finite: boolean = false
        if mo.flags.has(jsonflags::FORMAT_TAG) {
            if mo.arshal_values.format == "nonfinite" {
                allow_non_finite = true
            } else {
                return new_invalid_format_error(enc, t)
            }
        }
        let fv = va.value.float()
        if math::is_nan(fv) or math::is_inf(fv, 0) {
            if not allow_non_finite {
                let mutable err = fmt::errorf("unsupported value: %v", fv)
                if mo.flags.get(jsonflags::REPORT_ERRORS_WITH_LEGACY_SEMANTICS) {
                    err = &internal::ValueError { val: va.value.interface(), err: err }
                }
                return new_marshal_error_before(enc, t, err)
            }
            return enc.write_token(jsontext::float_val(fv))
        }
        if OPTIMIZE_COMMON and not mo.flags.get(jsonflags::ANY_WHITESPACE) and not stringify {
            xe.encode_buffer.buf = jsonwire::append_float(xe.state.tokens.may_append_delim(xe.encode_buffer.buf, '0'), fv, bits)
            xe.state.tokens.last.increment()
            if xe.need_flush() {
                return xe.flush()
            }
            return nil
        }
        let k = string_or_number_kind(stringify)
        return xe.append_raw(k, true, function(b: [byte]) -> ([byte], Error) {
            return (jsonwire::append_float(b, va.value.float(), bits), nil)
        })
    }
    fncs.unmarshal = function(dec: &jsontext::Decoder, va: AddressableValue, uo: &jsonopts::Struct) -> Error {
        let mutable xd = export_item.decoder(dec)
        let stringify = xd.state.tokens.last.need_object_name() or uo.flags.get(jsonflags::STRINGIFY_NUMBERS | jsonflags::STRING_TAG)
        let mutable allow_non_finite: boolean = false
        if uo.flags.has(jsonflags::FORMAT_TAG) {
            if uo.arshal_values.format == "nonfinite" {
                allow_non_finite = true
            } else {
                return new_invalid_format_error(dec, t)
            }
        }
        let mutable flags: jsonwire::ValueFlags = 0
        let (mutable val, err) = xd.read_value(&flags)
        if err != nil {
            return err
        }
        let k = val.kind()
        when k is {
            'n' => {
                if not uo.flags.get(jsonflags::MERGE_WITH_LEGACY_SEMANTICS) {
                    va.value.set_float(0)
                }
                return nil
            }
            '"' => {
                val = jsonwire::unquote_may_copy(val, flags.is_verbatim())
                if allow_non_finite {
                    when val as string is {
                        "NaN" => {
                            va.value.set_float(math::nan())
                            return nil
                        }
                        "Infinity" => {
                            va.value.set_float(math::inf(+1))
                            return nil
                        }
                        "-Infinity" => {
                            va.value.set_float(math::inf(-1))
                            return nil
                        }
                    }
                }
                if not stringify {
                    break
                }
                if uo.flags.get(jsonflags::STRINGIFY_WITH_LEGACY_SEMANTICS) {
                    let (n, err) = strconv::parse_float(val as string, bits)
                    if err != nil {
                        if val as string == "null" {
                            if not uo.flags.get(jsonflags::MERGE_WITH_LEGACY_SEMANTICS) {
                                va.value.set_float(0)
                            }
                            return nil
                        }
                        return new_unmarshal_error_after_with_value(dec, t, errors::unwrap(err))
                    }
                    va.value.set_float(n)
                    return nil
                }
                {
                    let (n, err) = jsonwire::consume_number(val)
                    if n != val.length() or err != nil {
                        return new_unmarshal_error_after_with_value(dec, t, strconv::err_syntax)
                    }
                }
                {
                    if stringify and k == '0' {
                        break
                    }
                    let (fv, err) = strconv::parse_float(val as string, bits)
                    if err != nil {
                        return new_unmarshal_error_after_with_value(dec, t, errors::unwrap(err))
                    }
                    va.value.set_float(fv)
                    return nil
                }
            }
            '0' => {
                if stringify and k == '0' {
                    break
                }
                let (fv, err) = strconv::parse_float(val as string, bits)
                if err != nil {
                    return new_unmarshal_error_after_with_value(dec, t, errors::unwrap(err))
                }
                va.value.set_float(fv)
                return nil
            }
        }
        return new_unmarshal_error_after(dec, t, nil)
    }
    return &fncs
}

function make_map_arshaler(t: reflect::Type) -> &Arshaler {
    let mutable fncs = Arshaler {}
    let mutable once = sync::Once {}
    let mutable key_fncs: &Arshaler = nil
    let mutable val_fncs: &Arshaler = nil
    let init = function() {
        key_fncs = lookup_arshaler(t.key())
        val_fncs = lookup_arshaler(t.elem())
    }
    let nillable_legacy_key = t.key().kind() == reflect::POINTER and implements_any(t.key(), text_marshaler_type, text_appender_type)
    fncs.marshal = function(mutable enc: &jsontext::Encoder, va: AddressableValue, mo: &jsonopts::Struct) -> Error {
        let mutable xe = export_item.encoder(enc)
        if xe.state.tokens.depth() > START_DETECTING_CYCLES_AFTER {
            {
                let err = visit_pointer(&xe.seen_pointers, va.value, mo)
                if err != nil {
                    return new_marshal_error_before(enc, t, err)
                }
            }
            defer leave_pointer(&xe.seen_pointers, va.value)
        }
        let mutable emit_null = mo.flags.get(jsonflags::FORMAT_NIL_MAP_AS_NULL)
        if mo.flags.has(jsonflags::TAG_FLAGS) {
            if mo.flags.get(jsonflags::STRING_TAG) and not mo.flags.get(jsonflags::REPORT_ERRORS_WITH_LEGACY_SEMANTICS) {
                return new_marshal_error_before(enc, t, err_invalid_string_tag)
            }
            if mo.flags.has(jsonflags::FORMAT_TAG) {
                when mo.arshal_values.format is {
                    "emitnull" => {
                        emit_null = true
                    }
                    "emitempty" => {
                        emit_null = false
                    }
                    _ => {
                        return new_invalid_format_error(enc, t)
                    }
                }
            }
        }
        let n = va.value.len()
        if n == 0 {
            if emit_null and va.value.is_nil() {
                return enc.write_token(jsontext::null)
            }
            if OPTIMIZE_COMMON and not mo.flags.get(jsonflags::ANY_WHITESPACE) and not xe.state.tokens.last.need_object_name() {
                xe.encode_buffer.buf = xe.state.tokens.may_append_delim(xe.encode_buffer.buf, '{').extend("{}")
                xe.state.tokens.last.increment()
                if xe.need_flush() {
                    return xe.flush()
                }
                return nil
            }
        }
        once.do(init)
        {
            let err = enc.write_token(jsontext::begin_object)
            if err != nil {
                return err
            }
        }
        if n > 0 {
            let mutable non_default_key = key_fncs.non_default
            let mutable marshal_key = key_fncs.marshal
            let mutable marshal_val = val_fncs.marshal
            if mo.arshal_values.marshalers != nil {
                let mutable ok: boolean = false
                (marshal_key, ok) = (assert_as<&Marshalers>(mo.arshal_values.marshalers)).lookup(marshal_key, t.key())
                (marshal_val, _) = (assert_as<&Marshalers>(mo.arshal_values.marshalers)).lookup(marshal_val, t.elem())
                non_default_key = non_default_key or ok
            }
            let k = new_addressable_value(t.key())
            let v = new_addressable_value(t.elem())
            if not non_default_key and map_key_with_unique_representation(k.value.kind(), mo.flags.get(jsonflags::ALLOW_INVALID_UTF8)) {
                xe.state.tokens.last.disable_namespace()
            }
            when {
                not mo.flags.get(jsonflags::DETERMINISTIC) or n <= 1 => {
                    {
                        let mutable iter = va.value.map_range()
                        while iter.next() {
                            k.value.set_iter_key(iter)
                            let mutable err = marshal_key(enc, k, mo)
                            if err != nil {
                                if mo.flags.get(jsonflags::CALL_METHODS_WITH_LEGACY_SEMANTICS) and errors::is(err, jsontext::err_non_string_name) and nillable_legacy_key and k.value.is_nil() {
                                    err = enc.write_token(jsontext::string_val(""))
                                }
                                if err != nil {
                                    {
                                        let (serr, ok) = try_as<&jsontext::SyntacticError>(err)
                                        if ok and serr.err == jsontext::err_non_string_name {
                                            err = new_marshal_error_before(enc, k.value.type(), err)
                                        }
                                    }
                                    return err
                                }
                            }
                            v.value.set_iter_value(iter)
                            {
                                let err = marshal_val(enc, v, mo)
                                if err != nil {
                                    return err
                                }
                            }
                        }
                    }
                }
                not non_default_key and t.key().kind() == reflect::STRING => {
                    let mutable names = get_strings(n)
                    {
                        let mutable i = 0
                        let mutable iter = va.value.map_range()
                        while i < n and iter.next() {
                            k.value.set_iter_key(iter)
                            (*names)[i] = k.value.string()
                            i += 1
                        }
                    }
                    slices::sort(*names)
                    for name in *names {
                        {
                            let err = enc.write_token(jsontext::string_val(name))
                            if err != nil {
                                return err
                            }
                        }
                        k.value.set_string(name)
                        v.value.set(va.value.map_index(k.value))
                        {
                            let err = marshal_val(enc, v, mo)
                            if err != nil {
                                return err
                            }
                        }
                    }
                    put_strings(names)
                }
                _ => {
                    struct Member {
                        name: string,
                        key: AddressableValue,
                        val: AddressableValue,
                    }
                    let mutable members = ([Member])::with_length(n)
                    let keys = reflect::make_slice(reflect::slice_of(t.key()), n, n)
                    let vals = reflect::make_slice(reflect::slice_of(t.elem()), n, n)
                    {
                        let mutable i = 0
                        let mutable iter = va.value.map_range()
                        while i < n and iter.next() {
                            let k = AddressableValue { value: keys.index(i), forced_addr: true }
                            k.value.set_iter_key(iter)
                            let v = AddressableValue { value: vals.index(i), forced_addr: true }
                            v.value.set_iter_value(iter)
                            let mutable err = marshal_key(enc, k, mo)
                            if err != nil {
                                if mo.flags.get(jsonflags::CALL_METHODS_WITH_LEGACY_SEMANTICS) and errors::is(err, jsontext::err_non_string_name) and nillable_legacy_key and k.value.is_nil() {
                                    err = enc.write_token(jsontext::string_val(""))
                                }
                                if err != nil {
                                    {
                                        let (serr, ok) = try_as<&jsontext::SyntacticError>(err)
                                        if ok and serr.err == jsontext::err_non_string_name {
                                            err = new_marshal_error_before(enc, k.value.type(), err)
                                        }
                                    }
                                    return err
                                }
                            }
                            let name = xe.unwrite_only_object_member_name()
                            members[i] = Member { name: name, key: k, val: v }
                            i += 1
                        }
                    }
                    slices::sort_func(members, function(x: Member, y: Member) -> integer {
                        return strings::compare(x.name, y.name)
                    })
                    for member in members {
                        {
                            let err = enc.write_token(jsontext::string_val(member.name))
                            if err != nil {
                                return err
                            }
                        }
                        {
                            let err = marshal_val(enc, member.val, mo)
                            if err != nil {
                                return err
                            }
                        }
                    }
                }
            }
        }
        {
            let err = enc.write_token(jsontext::end_object)
            if err != nil {
                return err
            }
        }
        return nil
    }
    fncs.unmarshal = function(mutable dec: &jsontext::Decoder, va: AddressableValue, uo: &jsonopts::Struct) -> Error {
        let mutable xd = export_item.decoder(dec)
        if uo.flags.has(jsonflags::TAG_FLAGS) {
            if uo.flags.get(jsonflags::STRING_TAG) and not uo.flags.get(jsonflags::REPORT_ERRORS_WITH_LEGACY_SEMANTICS) {
                return new_unmarshal_error_before_with_skipping(dec, t, err_invalid_string_tag)
            }
            if uo.flags.has(jsonflags::FORMAT_TAG) {
                when uo.arshal_values.format is {
                    "emitnull" | "emitempty" => {
                    }
                    _ => {
                        return new_invalid_format_error(dec, t)
                    }
                }
            }
        }
        let (tok, err) = dec.read_token()
        if err != nil {
            return err
        }
        let k = tok.kind()
        when k is {
            'n' => {
                va.value.set_zero()
                return nil
            }
            '{' => {
                once.do(init)
                if va.value.is_nil() {
                    va.value.set(reflect::make_map(t))
                }
                let mutable non_default_key = key_fncs.non_default
                let mutable unmarshal_key = key_fncs.unmarshal
                let mutable unmarshal_val = val_fncs.unmarshal
                if uo.arshal_values.unmarshalers != nil {
                    let mutable ok: boolean = false
                    (unmarshal_key, ok) = (assert_as<&Unmarshalers>(uo.arshal_values.unmarshalers)).lookup(unmarshal_key, t.key())
                    (unmarshal_val, _) = (assert_as<&Unmarshalers>(uo.arshal_values.unmarshalers)).lookup(unmarshal_val, t.elem())
                    non_default_key = non_default_key or ok
                }
                let k = new_addressable_value(t.key())
                let v = new_addressable_value(t.elem())
                if not non_default_key and map_key_with_unique_representation(k.value.kind(), uo.flags.get(jsonflags::ALLOW_INVALID_UTF8)) {
                    xd.state.tokens.last.disable_namespace()
                }
                let mutable seen = reflect::Value {}
                if not uo.flags.get(jsonflags::ALLOW_DUPLICATE_NAMES) and va.value.len() > 0 {
                    seen = reflect::make_map(reflect::map_of(k.value.type(), empty_struct_type))
                }
                let mutable err_unmarshal: Error = nil
                while dec.peek_kind() != '}' {
                    k.value.set_zero()
                    let mutable err = unmarshal_key(dec, k, uo)
                    if err != nil {
                        if is_fatal_error(err, uo.flags) {
                            return err
                        }
                        {
                            let err = dec.skip_value()
                            if err != nil {
                                return err
                            }
                        }
                        err_unmarshal = cmp::or_else(err_unmarshal, err)
                        continue
                    }
                    if k.value.kind() == reflect::INTERFACE and not k.value.is_nil() and not k.value.elem().type().comparable() {
                        let err = new_unmarshal_error_after(dec, t, fmt::errorf("invalid incomparable key type %v", k.value.elem().type()))
                        if not uo.flags.get(jsonflags::REPORT_ERRORS_WITH_LEGACY_SEMANTICS) {
                            return err
                        }
                        {
                            let err2 = dec.skip_value()
                            if err2 != nil {
                                return err2
                            }
                        }
                        err_unmarshal = cmp::or_else(err_unmarshal, err)
                        continue
                    }
                    {
                        let v2 = va.value.map_index(k.value)
                        if v2.is_valid() {
                            if not uo.flags.get(jsonflags::ALLOW_DUPLICATE_NAMES) and (not seen.is_valid() or seen.map_index(k.value).is_valid()) {
                                let name = xd.previous_token_or_value()
                                return new_duplicate_name_error(dec.stack_pointer(), nil, dec.input_offset() - len64(name))
                            }
                            if not uo.flags.get(jsonflags::MERGE_WITH_LEGACY_SEMANTICS) {
                                v.value.set(v2)
                            } else {
                                v.value.set_zero()
                            }
                        } else {
                            v.value.set_zero()
                        }
                    }
                    err = unmarshal_val(dec, v, uo)
                    va.value.set_map_index(k.value, v.value)
                    if seen.is_valid() {
                        seen.set_map_index(k.value, reflect::zero(empty_struct_type))
                    }
                    if err != nil {
                        if is_fatal_error(err, uo.flags) {
                            return err
                        }
                        err_unmarshal = cmp::or_else(err_unmarshal, err)
                    }
                }
                {
                    let (_, err) = dec.read_token()
                    if err != nil {
                        return err
                    }
                }
                return err_unmarshal
            }
        }
        return new_unmarshal_error_after_with_skipping(dec, t, nil)
    }
    return &fncs
}

// map_key_with_unique_representation reports whether all possible values of k
// marshal to a different JSON value, and whether all possible JSON values
// that can unmarshal into k unmarshal to different Go values.
// In other words, the representation must be a bijection.
function map_key_with_unique_representation(k: reflect::Kind, allow_invalid_utf8: boolean) -> boolean {
    when k is {
        reflect::BOOL | reflect::INT | reflect::INT8 | reflect::INT16 | reflect::INT32 | reflect::INT64 | reflect::UINT | reflect::UINT8 | reflect::UINT16 | reflect::UINT32 | reflect::UINT64 | reflect::UINTPTR => {
            return true
        }
        reflect::STRING => {
            return not allow_invalid_utf8
        }
        _ => {
            return false
        }
    }
}

let err_nil_field = errors::new("cannot set embedded pointer to unexported struct type")

let err_invalid_string_tag = errors::new("invalid use of `string` tag option")

function make_struct_arshaler(t: reflect::Type) -> &Arshaler {
    let mutable fncs = Arshaler {}
    let mutable once = sync::Once {}
    let mutable fields = StructFields {}
    let mutable err_init: &SemanticError = nil
    let init = function() {
        (fields, err_init) = make_struct_fields(t)
    }
    fncs.marshal = function(mutable enc: &jsontext::Encoder, va: AddressableValue, mutable mo: &jsonopts::Struct) -> Error {
        let mutable xe = export_item.encoder(enc)
        if mo.flags.has(jsonflags::TAG_FLAGS) {
            if mo.flags.get(jsonflags::STRING_TAG) and not mo.flags.get(jsonflags::REPORT_ERRORS_WITH_LEGACY_SEMANTICS) {
                return new_marshal_error_before(enc, t, err_invalid_string_tag)
            }
            if mo.flags.has(jsonflags::FORMAT_TAG) {
                return new_invalid_format_error(enc, t)
            }
        }
        once.do(init)
        if err_init != nil and not mo.flags.get(jsonflags::REPORT_ERRORS_WITH_LEGACY_SEMANTICS) {
            return new_marshal_error_before(enc, err_init.go_type, err_init.err)
        } else if fields.err_unsupported_format != nil and not mo.flags.get(jsonflags::FORMAT_TAG_SUPPORTED) {
            return new_marshal_error_before(enc, fields.err_unsupported_format.go_type, fields.err_unsupported_format.err)
        }
        {
            let err = enc.write_token(jsontext::begin_object)
            if err != nil {
                return err
            }
        }
        let mutable seen_idxs = UintSet {}
        let mutable prev_idx = -1
        xe.state.tokens.last.disable_namespace()
        for i in 0..<fields.flattened.length() {
            let f = &fields.flattened[i]
            let mutable v = AddressableValue { value: va.value.field(f.index0), forced_addr: va.forced_addr }
            if f.index.length() > 0 {
                v = v.field_by_index(f.index, false)
                if not v.value.is_valid() {
                    continue
                }
            }
            if (f.field_options.omitzero or mo.flags.get(jsonflags::OMIT_ZERO_STRUCT_FIELDS)) and ((f.is_zero == nil and v.value.is_zero()) or (f.is_zero != nil and f.is_zero(v))) {
                continue
            }
            if f.field_options.omitempty and mo.flags.get(jsonflags::OMIT_EMPTY_WITH_LEGACY_SEMANTICS) and is_legacy_empty(v) {
                continue
            }
            let mutable marshal = f.fncs.marshal
            let mutable non_default = f.fncs.non_default
            if mo.arshal_values.marshalers != nil {
                let mutable ok: boolean = false
                (marshal, ok) = (assert_as<&Marshalers>(mo.arshal_values.marshalers)).lookup(marshal, f.typ)
                non_default = non_default or ok
            }
            if f.field_options.omitempty and not mo.flags.get(jsonflags::OMIT_EMPTY_WITH_LEGACY_SEMANTICS) and not non_default and f.is_empty != nil and f.is_empty(v) {
                continue
            }
            if OPTIMIZE_COMMON {
                let mutable b = xe.encode_buffer.buf
                if xe.state.tokens.last.length() > 0 {
                    b = b.appending(',')
                    if mo.flags.get(jsonflags::SPACE_AFTER_COMMA) {
                        b = b.appending(' ')
                    }
                }
                if mo.flags.get(jsonflags::MULTILINE) {
                    b = xe.append_indent(b, xe.state.tokens.need_indent('"'))
                }
                let n0 = b.length()
                if not f.field_options.name_need_escape {
                    b = b.extend(f.field_options.quoted_name)
                } else {
                    (b, _) = jsonwire::append_quote(b, f.field_options.name as [byte], &mo.flags)
                }
                xe.encode_buffer.buf = b
                xe.state.names.replace_last_quoted_offset(n0)
                xe.state.tokens.last.increment()
            } else {
                {
                    let err = enc.write_token(jsontext::string_val(f.field_options.name))
                    if err != nil {
                        return err
                    }
                }
            }
            let flags_original = mo.flags
            if f.field_options.string {
                mo.flags.set(jsonflags::STRING_TAG | 1)
            }
            if f.field_options.format != "" {
                mo.flags.set(jsonflags::FORMAT_TAG | 1)
                mo.arshal_values.format = f.field_options.format
            }
            let err = marshal(enc, v, mo)
            mo.flags = flags_original
            mo.arshal_values.format = ""
            if err != nil {
                return err
            }
            if f.field_options.omitempty and not mo.flags.get(jsonflags::OMIT_EMPTY_WITH_LEGACY_SEMANTICS) {
                let mutable prev_name: &string = nil
                if prev_idx >= 0 {
                    prev_name = &fields.flattened[prev_idx].field_options.name
                }
                if xe.unwrite_empty_object_member(prev_name) {
                    continue
                }
            }
            if not mo.flags.get(jsonflags::ALLOW_DUPLICATE_NAMES) and fields.embedded_fallback != nil {
                seen_idxs.insert(f.id as uint)
            }
            prev_idx = f.id
        }
        if fields.embedded_fallback != nil {
            let mutable insert_unquoted_name: ([byte]) -> boolean = nil
            if not mo.flags.get(jsonflags::ALLOW_DUPLICATE_NAMES) {
                insert_unquoted_name = function(name: [byte]) -> boolean {
                    {
                        let folded_fields = fields.lookup_by_folded_name(name)
                        if folded_fields.length() > 0 {
                            {
                                let f = fields.by_actual_name[name as string]
                                if f != nil {
                                    return seen_idxs.insert(f.id as uint)
                                }
                            }
                            for f in folded_fields {
                                if f.match_folded_name(name, &mo.flags) {
                                    return seen_idxs.insert(f.id as uint)
                                }
                            }
                        }
                    }
                    return xe.state.namespaces.last().insert_unquoted(name)
                }
            }
            {
                let err = marshal_embedded_fallback_all(enc, va, mo, fields.embedded_fallback, insert_unquoted_name)
                if err != nil {
                    return err
                }
            }
        }
        {
            let err = enc.write_token(jsontext::end_object)
            if err != nil {
                return err
            }
        }
        return nil
    }
    fncs.unmarshal = function(mutable dec: &jsontext::Decoder, va: AddressableValue, mutable uo: &jsonopts::Struct) -> Error {
        let mutable xd = export_item.decoder(dec)
        if uo.flags.has(jsonflags::TAG_FLAGS) {
            if uo.flags.get(jsonflags::STRING_TAG) and not uo.flags.get(jsonflags::REPORT_ERRORS_WITH_LEGACY_SEMANTICS) {
                return new_unmarshal_error_before_with_skipping(dec, t, err_invalid_string_tag)
            }
            if uo.flags.has(jsonflags::FORMAT_TAG) {
                return new_invalid_format_error(dec, t)
            }
        }
        let (tok, err) = dec.read_token()
        if err != nil {
            return err
        }
        let k = tok.kind()
        when k is {
            'n' => {
                if not uo.flags.get(jsonflags::MERGE_WITH_LEGACY_SEMANTICS) {
                    va.value.set_zero()
                }
                return nil
            }
            '{' => {
                once.do(init)
                if err_init != nil and not uo.flags.get(jsonflags::REPORT_ERRORS_WITH_LEGACY_SEMANTICS) {
                    return new_unmarshal_error_after(dec, err_init.go_type, err_init.err)
                } else if fields.err_unsupported_format != nil and not uo.flags.get(jsonflags::FORMAT_TAG_SUPPORTED) {
                    return new_unmarshal_error_after(dec, fields.err_unsupported_format.go_type, fields.err_unsupported_format.err)
                }
                let mutable seen_idxs = UintSet {}
                xd.state.tokens.last.disable_namespace()
                let mutable err_unmarshal: Error = nil
                while dec.peek_kind() != '}' {
                    let mutable flags: jsonwire::ValueFlags = 0
                    let (val, mutable err) = xd.read_value(&flags)
                    if err != nil {
                        return err
                    }
                    let name = jsonwire::unquote_may_copy(val, flags.is_verbatim())
                    let mutable f = fields.by_actual_name[name as string]
                    if f == nil {
                        let mutable num_match: integer = 0
                        for f2 in fields.lookup_by_folded_name(name) {
                            if f2.match_folded_name(name, &uo.flags) {
                                if f == nil {
                                    f = f2
                                }
                                num_match += 1
                            }
                        }
                        if num_match > 1 and not uo.flags.get(jsonflags::REPORT_ERRORS_WITH_LEGACY_SEMANTICS) {
                            return new_unmarshal_error_after(dec, t, err_ambiguous_name)
                        }
                        if f == nil {
                            if uo.flags.get(jsonflags::REJECT_UNKNOWN_MEMBERS) and fields.embedded_fallback == nil {
                                let err = new_unmarshal_error_after(dec, t, err_unknown_name)
                                if not uo.flags.get(jsonflags::REPORT_ERRORS_WITH_LEGACY_SEMANTICS) {
                                    return err
                                }
                                err_unmarshal = cmp::or_else(err_unmarshal, err)
                            }
                            if not uo.flags.get(jsonflags::ALLOW_DUPLICATE_NAMES) and not xd.state.namespaces.last().insert_unquoted(name) {
                                return new_duplicate_name_error(dec.stack_pointer(), nil, dec.input_offset() - len64(val))
                            }
                            if fields.embedded_fallback == nil {
                                {
                                    let err = dec.skip_value()
                                    if err != nil {
                                        return err
                                    }
                                }
                            } else {
                                {
                                    let err = unmarshal_embedded_fallback_next(dec, va, uo, fields.embedded_fallback, val, name)
                                    if err != nil {
                                        if is_fatal_error(err, uo.flags) {
                                            return err
                                        }
                                        err_unmarshal = cmp::or_else(err_unmarshal, err)
                                    }
                                }
                            }
                            continue
                        }
                    }
                    if not uo.flags.get(jsonflags::ALLOW_DUPLICATE_NAMES) and not seen_idxs.insert(f.id as uint) {
                        return new_duplicate_name_error(dec.stack_pointer(), nil, dec.input_offset() - len64(val))
                    }
                    let mutable unmarshal = f.fncs.unmarshal
                    if uo.arshal_values.unmarshalers != nil {
                        (unmarshal, _) = (assert_as<&Unmarshalers>(uo.arshal_values.unmarshalers)).lookup(unmarshal, f.typ)
                    }
                    let flags_original = uo.flags
                    if f.field_options.string {
                        uo.flags.set(jsonflags::STRING_TAG | 1)
                    }
                    if f.field_options.format != "" {
                        uo.flags.set(jsonflags::FORMAT_TAG | 1)
                        uo.arshal_values.format = f.field_options.format
                    }
                    let mutable v = AddressableValue { value: va.value.field(f.index0), forced_addr: va.forced_addr }
                    if f.index.length() > 0 {
                        v = v.field_by_index(f.index, true)
                        if not v.value.is_valid() {
                            let err = new_unmarshal_error_before(dec, t, err_nil_field)
                            if not uo.flags.get(jsonflags::REPORT_ERRORS_WITH_LEGACY_SEMANTICS) {
                                return err
                            }
                            err_unmarshal = cmp::or_else(err_unmarshal, err)
                            unmarshal = function(mutable dec: &jsontext::Decoder, _: AddressableValue, _: &jsonopts::Struct) -> Error {
                                return dec.skip_value()
                            }
                        }
                    }
                    err = unmarshal(dec, v, uo)
                    uo.flags = flags_original
                    uo.arshal_values.format = ""
                    if err != nil {
                        if is_fatal_error(err, uo.flags) {
                            return err
                        }
                        err_unmarshal = cmp::or_else(err_unmarshal, err)
                    }
                }
                {
                    let (_, err) = dec.read_token()
                    if err != nil {
                        return err
                    }
                }
                return err_unmarshal
            }
        }
        return new_unmarshal_error_after_with_skipping(dec, t, nil)
    }
    return &fncs
}

function (mutable va: AddressableValue).field_by_index(index: [integer], may_alloc: boolean) -> AddressableValue {
    for i in index {
        va = va.indirect(may_alloc)
        if not va.value.is_valid() {
            return va
        }
        va = AddressableValue { value: va.value.field(i), forced_addr: va.forced_addr }
    }
    return va
}

function (mutable va: AddressableValue).indirect(may_alloc: boolean) -> AddressableValue {
    if va.value.kind() == reflect::POINTER {
        if va.value.is_nil() {
            if not may_alloc or not va.value.can_set() {
                return AddressableValue {}
            }
            va.value.set(reflect::new(va.value.type().elem()))
        }
        va = AddressableValue { value: va.value.elem(), forced_addr: false }
    }
    return va
}

// is_legacy_empty reports whether a value is empty according to the v1 definition.
function is_legacy_empty(v: AddressableValue) -> boolean {
    when v.value.kind() is {
        reflect::BOOL => {
            return v.value.bool() == false
        }
        reflect::INT | reflect::INT8 | reflect::INT16 | reflect::INT32 | reflect::INT64 => {
            return v.value.int() == 0
        }
        reflect::UINT | reflect::UINT8 | reflect::UINT16 | reflect::UINT32 | reflect::UINT64 | reflect::UINTPTR => {
            return v.value.uint() == 0
        }
        reflect::FLOAT32 | reflect::FLOAT64 => {
            return v.value.float() == 0
        }
        reflect::STRING | reflect::MAP | reflect::SLICE | reflect::ARRAY => {
            return v.value.len() == 0
        }
        reflect::POINTER | reflect::INTERFACE => {
            return v.value.is_nil()
        }
    }
    return false
}

function make_slice_arshaler(t: reflect::Type) -> &Arshaler {
    let mutable fncs = Arshaler {}
    let mutable once = sync::Once {}
    let mutable val_fncs: &Arshaler = nil
    let init = function() {
        val_fncs = lookup_arshaler(t.elem())
    }
    fncs.marshal = function(mutable enc: &jsontext::Encoder, va: AddressableValue, mo: &jsonopts::Struct) -> Error {
        let mutable xe = export_item.encoder(enc)
        if xe.state.tokens.depth() > START_DETECTING_CYCLES_AFTER {
            {
                let err = visit_pointer(&xe.seen_pointers, va.value, mo)
                if err != nil {
                    return new_marshal_error_before(enc, t, err)
                }
            }
            defer leave_pointer(&xe.seen_pointers, va.value)
        }
        let mutable emit_null = mo.flags.get(jsonflags::FORMAT_NIL_SLICE_AS_NULL)
        if mo.flags.has(jsonflags::TAG_FLAGS) {
            if mo.flags.get(jsonflags::STRING_TAG) and not mo.flags.get(jsonflags::REPORT_ERRORS_WITH_LEGACY_SEMANTICS) {
                return new_marshal_error_before(enc, t, err_invalid_string_tag)
            }
            if mo.flags.has(jsonflags::FORMAT_TAG) {
                when mo.arshal_values.format is {
                    "emitnull" => {
                        emit_null = true
                    }
                    "emitempty" => {
                        emit_null = false
                    }
                    _ => {
                        return new_invalid_format_error(enc, t)
                    }
                }
            }
        }
        let n = va.value.len()
        if n == 0 {
            if emit_null and va.value.is_nil() {
                return enc.write_token(jsontext::null)
            }
            if OPTIMIZE_COMMON and not mo.flags.get(jsonflags::ANY_WHITESPACE) and not xe.state.tokens.last.need_object_name() {
                xe.encode_buffer.buf = xe.state.tokens.may_append_delim(xe.encode_buffer.buf, '[').extend("[]")
                xe.state.tokens.last.increment()
                if xe.need_flush() {
                    return xe.flush()
                }
                return nil
            }
        }
        once.do(init)
        {
            let err = enc.write_token(jsontext::begin_array)
            if err != nil {
                return err
            }
        }
        let mutable marshal = val_fncs.marshal
        if mo.arshal_values.marshalers != nil {
            (marshal, _) = (assert_as<&Marshalers>(mo.arshal_values.marshalers)).lookup(marshal, t.elem())
        }
        for i in 0..<n {
            let v = AddressableValue { value: va.value.index(i), forced_addr: false }
            {
                let err = marshal(enc, v, mo)
                if err != nil {
                    return err
                }
            }
        }
        {
            let err = enc.write_token(jsontext::end_array)
            if err != nil {
                return err
            }
        }
        return nil
    }
    let empty_slice = reflect::make_slice(t, 0, 0)
    fncs.unmarshal = function(mutable dec: &jsontext::Decoder, va: AddressableValue, uo: &jsonopts::Struct) -> Error {
        if uo.flags.has(jsonflags::TAG_FLAGS) {
            if uo.flags.get(jsonflags::STRING_TAG) and not uo.flags.get(jsonflags::REPORT_ERRORS_WITH_LEGACY_SEMANTICS) {
                return new_unmarshal_error_before_with_skipping(dec, t, err_invalid_string_tag)
            }
            if uo.flags.has(jsonflags::FORMAT_TAG) {
                when uo.arshal_values.format is {
                    "emitnull" | "emitempty" => {
                    }
                    _ => {
                        return new_invalid_format_error(dec, t)
                    }
                }
            }
        }
        let (tok, err) = dec.read_token()
        if err != nil {
            return err
        }
        let k = tok.kind()
        when k is {
            'n' => {
                va.value.set_zero()
                return nil
            }
            '[' => {
                once.do(init)
                let mutable unmarshal = val_fncs.unmarshal
                if uo.arshal_values.unmarshalers != nil {
                    (unmarshal, _) = (assert_as<&Unmarshalers>(uo.arshal_values.unmarshalers)).lookup(unmarshal, t.elem())
                }
                let mutable must_zero = true
                let mutable cap = va.value.cap()
                if cap > 0 {
                    va.value.set_len(cap)
                }
                let mutable i: integer = 0
                let mutable err_unmarshal: Error = nil
                while dec.peek_kind() != ']' {
                    if i == cap {
                        va.value.grow(1)
                        cap = va.value.cap()
                        va.value.set_len(cap)
                        must_zero = false
                    }
                    let v = AddressableValue { value: va.value.index(i), forced_addr: false }
                    i += 1
                    if must_zero and not uo.flags.get(jsonflags::MERGE_WITH_LEGACY_SEMANTICS) {
                        v.value.set_zero()
                    }
                    {
                        let err = unmarshal(dec, v, uo)
                        if err != nil {
                            if is_fatal_error(err, uo.flags) {
                                va.value.set_len(i)
                                return err
                            }
                            err_unmarshal = cmp::or_else(err_unmarshal, err)
                        }
                    }
                }
                if i == 0 {
                    va.value.set(empty_slice)
                } else {
                    va.value.set_len(i)
                }
                {
                    let (_, err) = dec.read_token()
                    if err != nil {
                        return err
                    }
                }
                return err_unmarshal
            }
        }
        return new_unmarshal_error_after_with_skipping(dec, t, nil)
    }
    return &fncs
}

let err_array_underflow = errors::new("too few array elements")

let err_array_overflow = errors::new("too many array elements")

function make_array_arshaler(t: reflect::Type) -> &Arshaler {
    let mutable fncs = Arshaler {}
    let mutable once = sync::Once {}
    let mutable val_fncs: &Arshaler = nil
    let init = function() {
        val_fncs = lookup_arshaler(t.elem())
    }
    let n = t.len()
    fncs.marshal = function(mutable enc: &jsontext::Encoder, va: AddressableValue, mo: &jsonopts::Struct) -> Error {
        if mo.flags.has(jsonflags::TAG_FLAGS) {
            if mo.flags.get(jsonflags::STRING_TAG) and not mo.flags.get(jsonflags::REPORT_ERRORS_WITH_LEGACY_SEMANTICS) {
                return new_marshal_error_before(enc, t, err_invalid_string_tag)
            }
            if mo.flags.has(jsonflags::FORMAT_TAG) {
                return new_invalid_format_error(enc, t)
            }
        }
        once.do(init)
        {
            let err = enc.write_token(jsontext::begin_array)
            if err != nil {
                return err
            }
        }
        let mutable marshal = val_fncs.marshal
        if mo.arshal_values.marshalers != nil {
            (marshal, _) = (assert_as<&Marshalers>(mo.arshal_values.marshalers)).lookup(marshal, t.elem())
        }
        for i in 0..<n {
            let v = AddressableValue { value: va.value.index(i), forced_addr: va.forced_addr }
            {
                let err = marshal(enc, v, mo)
                if err != nil {
                    return err
                }
            }
        }
        {
            let err = enc.write_token(jsontext::end_array)
            if err != nil {
                return err
            }
        }
        return nil
    }
    fncs.unmarshal = function(mutable dec: &jsontext::Decoder, va: AddressableValue, uo: &jsonopts::Struct) -> Error {
        if uo.flags.has(jsonflags::TAG_FLAGS) {
            if uo.flags.get(jsonflags::STRING_TAG) and not uo.flags.get(jsonflags::REPORT_ERRORS_WITH_LEGACY_SEMANTICS) {
                return new_unmarshal_error_before_with_skipping(dec, t, err_invalid_string_tag)
            }
            if uo.flags.has(jsonflags::FORMAT_TAG) {
                return new_invalid_format_error(dec, t)
            }
        }
        let (tok, mutable err) = dec.read_token()
        if err != nil {
            return err
        }
        let k = tok.kind()
        when k is {
            'n' => {
                if not uo.flags.get(jsonflags::MERGE_WITH_LEGACY_SEMANTICS) {
                    va.value.set_zero()
                }
                return nil
            }
            '[' => {
                once.do(init)
                let mutable unmarshal = val_fncs.unmarshal
                if uo.arshal_values.unmarshalers != nil {
                    (unmarshal, _) = (assert_as<&Unmarshalers>(uo.arshal_values.unmarshalers)).lookup(unmarshal, t.elem())
                }
                let mutable i: integer = 0
                let mutable err_unmarshal: Error = nil
                let had_prior_err = export_item.decoder(dec).has_prior_err
                while dec.peek_kind() != ']' {
                    if i >= n {
                        {
                            let err = dec.skip_value()
                            if err != nil {
                                return err
                            }
                        }
                        err = err_array_overflow
                        continue
                    }
                    let v = AddressableValue { value: va.value.index(i), forced_addr: va.forced_addr }
                    if not uo.flags.get(jsonflags::MERGE_WITH_LEGACY_SEMANTICS) {
                        v.value.set_zero()
                    }
                    {
                        let err = unmarshal(dec, v, uo)
                        if err != nil {
                            if is_fatal_error(err, uo.flags) {
                                return err
                            }
                            err_unmarshal = cmp::or_else(err_unmarshal, err)
                        }
                    }
                    i += 1
                }
                while i < n {
                    va.value.index(i).set_zero()
                    err = err_array_underflow
                    i += 1
                }
                {
                    let (_, err) = dec.read_token()
                    if err != nil {
                        return err
                    }
                }
                if err != nil and not uo.flags.get(jsonflags::UNMARSHAL_ARRAY_FROM_ANY_LENGTH) {
                    export_item.decoder(dec).has_prior_err = had_prior_err
                    return new_unmarshal_error_after(dec, t, err)
                }
                return err_unmarshal
            }
        }
        return new_unmarshal_error_after_with_skipping(dec, t, nil)
    }
    return &fncs
}

function make_pointer_arshaler(t: reflect::Type) -> &Arshaler {
    let mutable fncs = Arshaler {}
    let mutable once = sync::Once {}
    let mutable val_fncs: &Arshaler = nil
    let init = function() {
        val_fncs = lookup_arshaler(t.elem())
    }
    fncs.marshal = function(mutable enc: &jsontext::Encoder, va: AddressableValue, mutable mo: &jsonopts::Struct) -> Error {
        let mutable xe = export_item.encoder(enc)
        if xe.state.tokens.depth() > START_DETECTING_CYCLES_AFTER {
            {
                let err = visit_pointer(&xe.seen_pointers, va.value, mo)
                if err != nil {
                    return new_marshal_error_before(enc, t, err)
                }
            }
            defer leave_pointer(&xe.seen_pointers, va.value)
        }
        if mo.flags.get(jsonflags::STRING_TAG) and mo.flags.get(jsonflags::STRINGIFY_WITH_LEGACY_SEMANTICS) and t.elem().kind() == reflect::POINTER {
            if not mo.flags.get(jsonflags::REPORT_ERRORS_WITH_LEGACY_SEMANTICS) {
                return new_marshal_error_before(enc, t, err_invalid_string_tag)
            }
            mo.flags.clear(jsonflags::STRING_TAG)
        }
        if va.value.is_nil() {
            return enc.write_token(jsontext::null)
        }
        once.do(init)
        let mutable marshal = val_fncs.marshal
        if mo.arshal_values.marshalers != nil {
            (marshal, _) = (assert_as<&Marshalers>(mo.arshal_values.marshalers)).lookup(marshal, t.elem())
        }
        let v = AddressableValue { value: va.value.elem(), forced_addr: false }
        return marshal(enc, v, mo)
    }
    fncs.unmarshal = function(mutable dec: &jsontext::Decoder, va: AddressableValue, mutable uo: &jsonopts::Struct) -> Error {
        if dec.peek_kind() == 'n' {
            {
                let (_, err) = dec.read_token()
                if err != nil {
                    return err
                }
            }
            va.value.set_zero()
            return nil
        }
        if uo.flags.get(jsonflags::STRING_TAG) and uo.flags.get(jsonflags::STRINGIFY_WITH_LEGACY_SEMANTICS) and t.elem().kind() == reflect::POINTER {
            if not uo.flags.get(jsonflags::REPORT_ERRORS_WITH_LEGACY_SEMANTICS) {
                return new_unmarshal_error_before_with_skipping(dec, t, err_invalid_string_tag)
            }
            uo.flags.clear(jsonflags::STRING_TAG)
        }
        once.do(init)
        let mutable unmarshal = val_fncs.unmarshal
        if uo.arshal_values.unmarshalers != nil {
            (unmarshal, _) = (assert_as<&Unmarshalers>(uo.arshal_values.unmarshalers)).lookup(unmarshal, t.elem())
        }
        if va.value.is_nil() {
            va.value.set(reflect::new(t.elem()))
        }
        let v = AddressableValue { value: va.value.elem(), forced_addr: false }
        {
            let err = unmarshal(dec, v, uo)
            if err != nil {
                return err
            }
        }
        if uo.flags.get(jsonflags::STRING_TAG) and uo.flags.get(jsonflags::STRINGIFY_WITH_LEGACY_SEMANTICS) {
            if export_item.decoder(dec).previous_token_or_value() as string == "\"null\"" {
                va.value.set_zero()
            }
        }
        return nil
    }
    return &fncs
}

function make_interface_arshaler(t: reflect::Type) -> &Arshaler {
    let mutable fncs = Arshaler {}
    let mutable which_marshaler: reflect::Type = nil
    for iface in all_marshaler_types {
        if t.implements(iface) {
            which_marshaler = t
            break
        }
    }
    fncs.marshal = function(mutable enc: &jsontext::Encoder, mutable va: AddressableValue, mutable mo: &jsonopts::Struct) -> Error {
        if mo.flags.has(jsonflags::TAG_FLAGS) {
            if mo.flags.get(jsonflags::STRING_TAG) {
                if not mo.flags.get(jsonflags::REPORT_ERRORS_WITH_LEGACY_SEMANTICS) {
                    return new_marshal_error_before(enc, t, err_invalid_string_tag)
                }
                if mo.flags.get(jsonflags::STRINGIFY_WITH_LEGACY_SEMANTICS) {
                    mo.flags.clear(jsonflags::STRING_TAG)
                }
            }
            if mo.flags.has(jsonflags::FORMAT_TAG) {
                return new_invalid_format_error(enc, t)
            }
        }
        if va.value.is_nil() {
            return enc.write_token(jsontext::null)
        } else if mo.flags.get(jsonflags::CALL_METHODS_WITH_LEGACY_SEMANTICS) and which_marshaler != nil {
            if va.value.elem().kind() == reflect::POINTER and va.value.elem().is_nil() {
                let v2 = new_addressable_value(which_marshaler)
                when which_marshaler is {
                    json_marshaler_to_type => {
                        v2.value.set(reflect::value_of(Anon_arshal_default_0 { marshaler_to: assert_as<MarshalerTo>(va.value.elem().interface()) }))
                    }
                    json_marshaler_type => {
                        v2.value.set(reflect::value_of(Anon_arshal_default_1 { marshaler: assert_as<Marshaler>(va.value.elem().interface()) }))
                    }
                    text_appender_type => {
                        v2.value.set(reflect::value_of(Anon_arshal_default_2 { text_appender: assert_as<encoding::TextAppender>(va.value.elem().interface()) }))
                    }
                    text_marshaler_type => {
                        v2.value.set(reflect::value_of(Anon_arshal_default_3 { text_marshaler: assert_as<encoding::TextMarshaler>(va.value.elem().interface()) }))
                    }
                }
                va = v2
            }
        }
        let v = new_addressable_value(va.value.elem().type())
        v.value.set(va.value.elem())
        let mutable marshal = lookup_arshaler(v.value.type()).marshal
        if mo.arshal_values.marshalers != nil {
            (marshal, _) = (assert_as<&Marshalers>(mo.arshal_values.marshalers)).lookup(marshal, v.value.type())
        }
        if OPTIMIZE_COMMON and t == any_type and not mo.flags.get(jsonflags::STRINGIFY_NUMBERS | jsonflags::TAG_FLAGS) and (mo.arshal_values.marshalers == nil or not (assert_as<&Marshalers>(mo.arshal_values.marshalers)).from_any) {
            return marshal_value_any(enc, va.value.elem().interface(), mo)
        }
        return marshal(enc, v, mo)
    }
    fncs.unmarshal = function(mutable dec: &jsontext::Decoder, va: AddressableValue, mutable uo: &jsonopts::Struct) -> Error {
        if uo.flags.has(jsonflags::TAG_FLAGS) {
            if uo.flags.get(jsonflags::STRING_TAG) {
                if not uo.flags.get(jsonflags::REPORT_ERRORS_WITH_LEGACY_SEMANTICS) {
                    return new_unmarshal_error_before_with_skipping(dec, t, err_invalid_string_tag)
                }
                if uo.flags.get(jsonflags::STRINGIFY_WITH_LEGACY_SEMANTICS) {
                    uo.flags.clear(jsonflags::STRING_TAG)
                }
            }
            if uo.flags.has(jsonflags::FORMAT_TAG) {
                return new_invalid_format_error(dec, t)
            }
        }
        if uo.flags.get(jsonflags::MERGE_WITH_LEGACY_SEMANTICS) and not va.value.is_nil() {
            let e = va.value.elem()
            if e.kind() == reflect::POINTER and not e.is_nil() {
                if dec.peek_kind() == 'n' and e.elem().kind() == reflect::POINTER {
                    {
                        let (_, err) = dec.read_token()
                        if err != nil {
                            return err
                        }
                    }
                    va.value.elem().elem().set_zero()
                    return nil
                }
            } else {
                va.value.set_zero()
            }
        }
        if dec.peek_kind() == 'n' {
            {
                let (_, err) = dec.read_token()
                if err != nil {
                    return err
                }
            }
            va.value.set_zero()
            return nil
        }
        let mutable v = AddressableValue {}
        if va.value.is_nil() {
            if OPTIMIZE_COMMON and t == any_type and not uo.flags.get(jsonflags::ALLOW_DUPLICATE_NAMES | jsonflags::FORMAT_TAG) and (uo.arshal_values.unmarshalers == nil or not (assert_as<&Unmarshalers>(uo.arshal_values.unmarshalers)).from_any) {
                let (v, err) = unmarshal_value_any(dec, uo)
                if v != nil {
                    va.value.set(reflect::value_of(v))
                }
                return err
            }
            let k = dec.peek_kind()
            if not is_any_type(t) {
                return new_unmarshal_error_before_with_skipping(dec, t, internal::err_nil_interface)
            }
            when k is {
                'f' | 't' => {
                    v = new_addressable_value(bool_type)
                }
                '"' => {
                    v = new_addressable_value(string_type)
                }
                '0' => {
                    if uo.flags.get(jsonflags::UNMARSHAL_ANY_WITH_RAW_NUMBER) {
                        v = AddressableValue { value: reflect::value_of(internal::new_raw_number()).elem(), forced_addr: true }
                    } else {
                        v = new_addressable_value(float64_type)
                    }
                }
                '{' => {
                    v = new_addressable_value(map_string_any_type)
                }
                '[' => {
                    v = new_addressable_value(slice_any_type)
                }
                _ => {
                    let (_, err) = dec.read_value()
                    return err
                }
            }
        } else {
            v = new_addressable_value(va.value.elem().type())
            v.value.set(va.value.elem())
        }
        let mutable unmarshal = lookup_arshaler(v.value.type()).unmarshal
        if uo.arshal_values.unmarshalers != nil {
            (unmarshal, _) = (assert_as<&Unmarshalers>(uo.arshal_values.unmarshalers)).lookup(unmarshal, v.value.type())
        }
        let err = unmarshal(dec, v, uo)
        va.value.set(v.value)
        return err
    }
    return &fncs
}

// is_any_type reports whether t is equivalent to the any interface type.
function is_any_type(t: reflect::Type) -> boolean {
    return t == any_type or any_type.implements(t)
}

function make_invalid_arshaler(t: reflect::Type) -> &Arshaler {
    let mutable fncs = Arshaler {}
    fncs.marshal = function(enc: &jsontext::Encoder, va: AddressableValue, mo: &jsonopts::Struct) -> Error {
        return new_marshal_error_before(enc, t, nil)
    }
    fncs.unmarshal = function(mutable dec: &jsontext::Decoder, va: AddressableValue, uo: &jsonopts::Struct) -> Error {
        if uo.flags.get(jsonflags::REPORT_ERRORS_WITH_LEGACY_SEMANTICS) {
            {
                let (val, err) = dec.read_value()
                when {
                    err != nil => {
                        return err
                    }
                    val.kind() == 'n' => {
                        return nil
                    }
                    _ => {
                        return new_unmarshal_error_after(dec, t, nil)
                    }
                }
            }
        }
        return new_unmarshal_error_before(dec, t, nil)
    }
    return &fncs
}

function string_or_number_kind(is_string: boolean) -> jsontext::Kind {
    if is_string {
        return '"'
    } else {
        return '0'
    }
}

type UintSet64 = uint64

function (s: UintSet64).has(i: uint) -> boolean {
    return s & (1 << i) > 0
}

function (mutable s: &UintSet64).set(i: uint) {
    *s |= 1 << i
}

// UintSet is a set of unsigned integers.
// It is optimized for most integers being close to zero.
struct UintSet {
    lo: UintSet64,
    hi: [UintSet64],
}

// UintSet.has reports whether i is in the set.
function (s: &UintSet).has(mutable i: uint) -> boolean {
    if i < 64 {
        return s.lo.has(i)
    } else {
        i -= 64
        let i_hi = (i / 64) as integer
        let i_lo = i % 64
        return i_hi < s.hi.length() and s.hi[i_hi].has(i_lo)
    }
}

// UintSet.insert inserts i into the set and reports whether it was the first insertion.
function (mutable s: &UintSet).insert(mutable i: uint) -> boolean {
    if i < 64 {
        let has = s.lo.has(i)
        s.lo.set(i)
        return not has
    } else {
        i -= 64
        let i_hi = (i / 64) as integer
        let i_lo = i % 64
        if i_hi >= s.hi.length() {
            s.hi = s.hi.extend(([UintSet64])::with_length(i_hi + 1 - s.hi.length()))
            s.hi = s.hi[..<s.hi.capacity()]
        }
        let has = s.hi[i_hi].has(i_lo)
        s.hi[i_hi].set(i_lo)
        return not has
    }
}

struct Anon_arshal_default_0 {
    export marshaler_to: MarshalerTo,
}

export function (self_recv: Anon_arshal_default_0).marshal_json_to(p_0: &jsontext::Encoder) -> Error {
    return self_recv.marshaler_to.marshal_json_to(p_0)
}

struct Anon_arshal_default_1 {
    export marshaler: Marshaler,
}

export function (self_recv: Anon_arshal_default_1).marshal_json() -> ([byte], Error) {
    return self_recv.marshaler.marshal_json()
}

struct Anon_arshal_default_2 {
    export text_appender: encoding::TextAppender,
}

export function (self_recv: Anon_arshal_default_2).append_text(b: [byte]) -> ([byte], Error) {
    return self_recv.text_appender.append_text(b)
}

struct Anon_arshal_default_3 {
    export text_marshaler: encoding::TextMarshaler,
}

export function (self_recv: Anon_arshal_default_3).marshal_text() -> ([byte], Error) {
    return self_recv.text_marshaler.marshal_text()
}

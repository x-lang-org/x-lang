// Copyright 2022 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.
//go:build goexperiment.jsonv2

// Translated from go1.27.5 src/encoding/json/v2/arshal_any.go
module json

import cmp
import errors
import math
import reflect
import slices
import strconv
import encoding.json.internal
import encoding.json.internal.jsonflags
import encoding.json.internal.jsonopts
import encoding.json.internal.jsonwire
import encoding.json.jsontext

// marshal_value_any marshals a Go any as a JSON value.
// This assumes that there are no special formatting directives
// for any possible nested value.
function marshal_value_any(mutable enc: &jsontext::Encoder, val: any, mo: &jsonopts::Struct) -> Error {
    when val is {
        nil => {
            return enc.write_token(jsontext::null)
        }
        boolean as val => {
            return enc.write_token(jsontext::bool_val(val))
        }
        string as val => {
            return enc.write_token(jsontext::string_val(val))
        }
        float as val => {
            if math::is_nan(val) or math::is_inf(val, 0) {
                break
            }
            return enc.write_token(jsontext::float_val(val))
        }
        {string: any} as val => {
            return marshal_object_any(enc, val, mo)
        }
        [any] as val => {
            return marshal_array_any(enc, val, mo)
        }
    }
    let v = new_addressable_value(reflect::type_of(val))
    v.value.set(reflect::value_of(val))
    let mutable marshal = lookup_arshaler(v.value.type()).marshal
    if mo.arshal_values.marshalers != nil {
        (marshal, _) = (assert_as<&Marshalers>(mo.arshal_values.marshalers)).lookup(marshal, v.value.type())
    }
    return marshal(enc, v, mo)
}

// unmarshal_value_any unmarshals a JSON value as a Go any.
// This assumes that there are no special formatting directives
// for any possible nested value.
// Duplicate names must be rejected since this does not implement merging.
function unmarshal_value_any(mutable dec: &jsontext::Decoder, uo: &jsonopts::Struct) -> (any, Error) {
    {
        let k = dec.peek_kind()
        when k is {
            '{' => {
                return unmarshal_object_any(dec, uo)
            }
            '[' => {
                return unmarshal_array_any(dec, uo)
            }
            _ => {
                let mutable xd = export_item.decoder(dec)
                let mutable flags: jsonwire::ValueFlags = 0
                let (mutable val, err) = xd.read_value(&flags)
                if err != nil {
                    return (nil, err)
                }
                when val.kind() is {
                    'n' => {
                        return (nil, nil)
                    }
                    'f' => {
                        return (false, nil)
                    }
                    't' => {
                        return (true, nil)
                    }
                    '"' => {
                        val = jsonwire::unquote_may_copy(val, flags.is_verbatim())
                        if xd.string_cache == nil {
                            xd.string_cache = &StringCache::zero()
                        }
                        return (make_string(xd.string_cache, val), nil)
                    }
                    '0' => {
                        if uo.flags.get(jsonflags::UNMARSHAL_ANY_WITH_RAW_NUMBER) {
                            return (internal::raw_number_of(val), nil)
                        }
                        let (fv, err) = strconv::parse_float(val as string, 64)
                        if err != nil {
                            return (0.0, new_unmarshal_error_after_with_value(dec, float64_type, errors::unwrap(err)))
                        }
                        return (fv, nil)
                    }
                    _ => {
                        panic("BUG: invalid kind: " + k.string())
                    }
                }
            }
        }
    }
}

// marshal_object_any marshals a Go map[string]any as a JSON object
// (or as a JSON null if nil and `jsonflags::FORMAT_NIL_MAP_AS_NULL`).
function marshal_object_any(mutable enc: &jsontext::Encoder, obj: {string: any}, mo: &jsonopts::Struct) -> Error {
    let mutable xe = export_item.encoder(enc)
    if xe.state.tokens.depth() > START_DETECTING_CYCLES_AFTER {
        let v = reflect::value_of(obj)
        {
            let err = visit_pointer(&xe.seen_pointers, v, mo)
            if err != nil {
                return new_marshal_error_before(enc, map_string_any_type, err)
            }
        }
        defer leave_pointer(&xe.seen_pointers, v)
    }
    if obj.length() == 0 {
        if mo.flags.get(jsonflags::FORMAT_NIL_MAP_AS_NULL) and obj == nil {
            return enc.write_token(jsontext::null)
        }
        if not mo.flags.get(jsonflags::ANY_WHITESPACE) and not xe.state.tokens.last.need_object_name() {
            xe.encode_buffer.buf = xe.state.tokens.may_append_delim(xe.encode_buffer.buf, '{').extend("{}")
            xe.state.tokens.last.increment()
            if xe.need_flush() {
                return xe.flush()
            }
            return nil
        }
    }
    {
        let err = enc.write_token(jsontext::begin_object)
        if err != nil {
            return err
        }
    }
    if not mo.flags.get(jsonflags::ALLOW_INVALID_UTF8) {
        xe.state.tokens.last.disable_namespace()
    }
    if not mo.flags.get(jsonflags::DETERMINISTIC) or obj.length() <= 1 {
        for (name, val) in obj {
            {
                let err = enc.write_token(jsontext::string_val(name))
                if err != nil {
                    return err
                }
            }
            {
                let err = marshal_value_any(enc, val, mo)
                if err != nil {
                    return err
                }
            }
        }
    } else {
        let mutable names = get_strings(obj.length())
        let mutable i: integer = 0
        for name in obj.keys() {
            (*names)[i] = name
            i += 1
        }
        slices::sort(*names)
        for name in *names {
            {
                let err = enc.write_token(jsontext::string_val(name))
                if err != nil {
                    return err
                }
            }
            {
                let err = marshal_value_any(enc, obj[name], mo)
                if err != nil {
                    return err
                }
            }
        }
        put_strings(names)
    }
    {
        let err = enc.write_token(jsontext::end_object)
        if err != nil {
            return err
        }
    }
    return nil
}

// unmarshal_object_any unmarshals a JSON object as a Go map[string]any.
// It panics if not decoding a JSON object.
function unmarshal_object_any(mutable dec: &jsontext::Decoder, uo: &jsonopts::Struct) -> ({string: any}, Error) {
    {
        let (tok, err) = dec.read_token()
        when {
            err != nil => {
                return (nil, err)
            }
            tok.kind() != '{' => {
                panic("BUG: invalid kind: " + tok.kind().string())
            }
        }
    }
    let mutable obj = ({string: any})::new()
    if not uo.flags.get(jsonflags::ALLOW_INVALID_UTF8) {
        export_item.decoder(dec).state.tokens.last.disable_namespace()
    }
    let mutable err_unmarshal: Error = nil
    while dec.peek_kind() != '}' {
        let (tok, mutable err) = dec.read_token()
        if err != nil {
            return (obj, err)
        }
        let name = tok.string()
        {
            let (_, ok) = obj[name]
            if ok {
                let name = export_item.decoder(dec).previous_token_or_value()
                let err = new_duplicate_name_error(dec.stack_pointer(), nil, dec.input_offset() - len64(name))
                return (obj, err)
            }
        }
        let mutable val: any = nil
        (val, err) = unmarshal_value_any(dec, uo)
        obj[name] = val
        if err != nil {
            if is_fatal_error(err, uo.flags) {
                return (obj, err)
            }
            err_unmarshal = cmp::or_else(err_unmarshal, err)
        }
    }
    {
        let (_, err) = dec.read_token()
        if err != nil {
            return (obj, err)
        }
    }
    return (obj, err_unmarshal)
}

// marshal_array_any marshals a Go []any as a JSON array
// (or as a JSON null if nil and `jsonflags::FORMAT_NIL_SLICE_AS_NULL`).
function marshal_array_any(mutable enc: &jsontext::Encoder, arr: [any], mo: &jsonopts::Struct) -> Error {
    let mutable xe = export_item.encoder(enc)
    if xe.state.tokens.depth() > START_DETECTING_CYCLES_AFTER {
        let v = reflect::value_of(arr)
        {
            let err = visit_pointer(&xe.seen_pointers, v, mo)
            if err != nil {
                return new_marshal_error_before(enc, slice_any_type, err)
            }
        }
        defer leave_pointer(&xe.seen_pointers, v)
    }
    if arr.length() == 0 {
        if mo.flags.get(jsonflags::FORMAT_NIL_SLICE_AS_NULL) and arr == nil {
            return enc.write_token(jsontext::null)
        }
        if not mo.flags.get(jsonflags::ANY_WHITESPACE) and not xe.state.tokens.last.need_object_name() {
            xe.encode_buffer.buf = xe.state.tokens.may_append_delim(xe.encode_buffer.buf, '[').extend("[]")
            xe.state.tokens.last.increment()
            if xe.need_flush() {
                return xe.flush()
            }
            return nil
        }
    }
    {
        let err = enc.write_token(jsontext::begin_array)
        if err != nil {
            return err
        }
    }
    for val in arr {
        {
            let err = marshal_value_any(enc, val, mo)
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

// unmarshal_array_any unmarshals a JSON array as a Go []any.
// It panics if not decoding a JSON array.
function unmarshal_array_any(mutable dec: &jsontext::Decoder, uo: &jsonopts::Struct) -> ([any], Error) {
    {
        let (tok, err) = dec.read_token()
        when {
            err != nil => {
                return (nil, err)
            }
            tok.kind() != '[' => {
                panic("BUG: invalid kind: " + tok.kind().string())
            }
        }
    }
    let mutable arr: [any] = []
    let mutable err_unmarshal: Error = nil
    while dec.peek_kind() != ']' {
        let (val, err) = unmarshal_value_any(dec, uo)
        arr = arr.appending(val)
        if err != nil {
            if is_fatal_error(err, uo.flags) {
                return (arr, err)
            }
            err_unmarshal = cmp::or_else(err_unmarshal, err)
        }
    }
    {
        let (_, err) = dec.read_token()
        if err != nil {
            return (arr, err)
        }
    }
    return (arr, err_unmarshal)
}

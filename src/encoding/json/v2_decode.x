// Copyright 2010 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.
//go:build goexperiment.jsonv2
// Represents JSON data structure using native Go types: booleans, floats,
// strings, arrays, and maps.

// Translated from go1.27.5 src/encoding/json/v2_decode.go
module json

import cmp
import fmt
import reflect
import strconv
import strings
import encoding.json.internal.jsonwire
import encoding.json.jsontext
import encoding.json.v2 as jsonv2

// unmarshal parses the JSON-encoded data and stores the result
// in the value pointed to by v. If v is nil or not a pointer,
// Unmarshal returns an `InvalidUnmarshalError`.
// Unmarshal uses the inverse of the encodings that
// `marshal` uses, allocating maps, slices, and pointers as necessary,
// with the following additional rules:
// To unmarshal JSON into a pointer, Unmarshal first handles the case of
// the JSON being the JSON literal null. In that case, Unmarshal sets
// the pointer to nil. Otherwise, Unmarshal unmarshals the JSON into
// the value pointed at by the pointer. If the pointer is nil, Unmarshal
// allocates a new value for it to point to.
// The JSON input is decoded according the following rules:
// - If the value type implements `jsonv2::UnmarshalerFrom`,
// then the UnmarshalJSONFrom method is called to decode the JSON value.
// If the method returns `errors::err_unsupported`,
// then the input is decoded according to subsequent rules.
// - If the value type implements `Unmarshaler`,
// then the UnmarshalJSON method is called to decode the JSON value,
// including when the input is a JSON null.
// - If the value implements `encoding::TextUnmarshaler` and
// the input is a JSON string, then the UnmarshalText method
// is called with the unquoted form of the string.
// Otherwise, Unmarshal uses the following type-dependent default decodings:
// To unmarshal JSON into a struct, Unmarshal matches incoming object
// keys to the keys used by `marshal` (either the struct field name or its tag),
// preferring an exact match but also accepting a case-insensitive match. By
// default, object keys which don't have a corresponding struct field are
// ignored (see `Decoder.disallow_unknown_fields` for an alternative).
// To unmarshal JSON into an interface value,
// Unmarshal stores one of these in the interface value:
// - bool, for JSON booleans
// - float64, for JSON numbers
// - string, for JSON strings
// - []any, for JSON arrays
// - map[string]any, for JSON objects
// - nil for JSON null
// To unmarshal a JSON array into a slice, Unmarshal decodes each JSON array
// element into the corresponding slice element, reusing existing slice
// elements in-place. The slice grows to accommodate additional elements,
// or is truncated if the JSON array is shorter.
// As a special case, to unmarshal an empty JSON array into a slice,
// Unmarshal replaces the slice with a new empty slice.
// To unmarshal a JSON array into a Go array, Unmarshal decodes
// JSON array elements into corresponding Go array elements.
// If the Go array is smaller than the JSON array,
// the additional JSON array elements are discarded.
// If the JSON array is smaller than the Go array,
// the additional Go array elements are set to zero values.
// To unmarshal a JSON object into a map, Unmarshal first establishes a map to
// use. If the map is nil, Unmarshal allocates a new map. Otherwise Unmarshal
// reuses the existing map, keeping existing entries. Unmarshal then stores
// key-value pairs from the JSON object into the map. The map's key type must
// either be any string type, an integer, or implement `encoding::TextUnmarshaler`.
// If the JSON-encoded data contain a syntax error, Unmarshal returns a `SyntaxError`.
// If a JSON value is not appropriate for a given target type,
// or if a JSON number overflows the target type, Unmarshal
// skips that field and completes the unmarshaling as best it can.
// If no more serious errors are encountered, Unmarshal returns
// an `UnmarshalTypeError` describing the earliest such error. In any
// case, it's not guaranteed that all the remaining fields following
// the problematic one will be unmarshaled into the target object.
// The JSON null value unmarshals into an interface, map, pointer, or slice
// by setting that Go value to nil. Because null is often used in JSON to mean
// “not present,” unmarshaling a JSON null into any other Go type has no effect
// on the value and produces no error.
// When unmarshaling quoted strings, invalid UTF-8 or
// invalid UTF-16 surrogate pairs are not treated as an error.
// Instead, they are replaced by the Unicode replacement
// character U+FFFD.
export function unmarshal(data: [byte], v: any) -> Error {
    return jsonv2::unmarshal(data, v, default_options_v1())
}

// Unmarshaler is the interface implemented by types
// that can unmarshal a JSON description of themselves.
// The input can be assumed to be a valid encoding of
// a JSON value. UnmarshalJSON must copy the JSON data
// if it wishes to retain the data after returning.
export alias Unmarshaler = jsonv2::Unmarshaler

// An UnmarshalTypeError describes a JSON value that was
// not appropriate for a value of a specific Go type.
export struct UnmarshalTypeError {
    export value: string,
    export type: reflect::Type,
    export offset: int64,
    export struct: string,
    export field: string,
    export err: Error,
}

export function (e: &UnmarshalTypeError).error() -> string {
    let mutable s: string = ""
    if e.struct != "" or e.field != "" {
        let mutable into_what = "Go struct field "
        let i = strings::last_index_byte(e.field, '.') + ".".length()
        if e.field[i..].length() > 0 and strings::trim_right(e.field[i..], "0123456789") == "" {
            into_what = ""
        }
        s = "json: cannot unmarshal " + e.value + " into " + into_what + e.struct + "." + e.field + " of type " + e.type.string()
    } else {
        s = "json: cannot unmarshal " + e.value + " into Go value of type " + e.type.string()
    }
    if e.err != nil {
        s += ": " + e.err.error()
    }
    return s
}

export function (e: &UnmarshalTypeError).unwrap() -> Error {
    return e.err
}

// An UnmarshalFieldError describes a JSON object key that
// led to an unexported (and therefore unwritable) struct field.
// Deprecated: No longer used; kept for compatibility.
export struct UnmarshalFieldError {
    export key: string,
    export type: reflect::Type,
    export field: reflect::StructField,
}

export function (e: &UnmarshalFieldError).error() -> string {
    return "json: cannot unmarshal object key " + strconv::quote(e.key) + " into unexported field " + e.field.name + " of type " + e.type.string()
}

// An InvalidUnmarshalError describes an invalid argument passed to `unmarshal`.
// (The argument to `unmarshal` must be a non-nil pointer.)
export struct InvalidUnmarshalError {
    export type: reflect::Type,
}

export function (e: &InvalidUnmarshalError).error() -> string {
    if e.type == nil {
        return "json: Unmarshal(nil)"
    }
    if e.type.kind() != reflect::POINTER {
        return "json: Unmarshal(non-pointer " + e.type.string() + ")"
    }
    return "json: Unmarshal(nil " + e.type.string() + ")"
}

// A Number represents a JSON number literal.
export type Number = string

// Number.string returns the literal text of the number.
export function (n: Number).string() -> string {
    return n as string
}

// Number.float64 returns the number as a float64.
export function (n: Number).float64() -> (float, Error) {
    return strconv::parse_float(n as string, 64)
}

// Number.int64 returns the number as an int64.
export function (n: Number).int64() -> (int64, Error) {
    return strconv::parse_int(n as string, 10, 64)
}

let number_type = reflect::type_for<Number>()

// Number.marshal_json_to implements `jsonv2::MarshalerTo`.
export function (mutable n: Number).marshal_json_to(mutable enc: &jsontext::Encoder) -> Error {
    let opts = enc.options()
    let (mutable stringify, _) = jsonv2::get_option(opts, jsonv2::stringify_numbers)
    {
        let (k, n) = enc.stack_index(enc.stack_depth())
        if k == '{' and n % 2 == 0 {
            stringify = true
        }
    }
    n = cmp::or_else(n, "0")
    let mutable num: [byte] = nil
    let mutable val = enc.available_buffer()
    if stringify {
        val = val.appending('"')
        val = val.extend(n)
        val = val.appending('"')
        num = val["\"".length()..<val.length() - "\"".length()]
    } else {
        val = val.extend(n)
        num = val
    }
    {
        let (n, err) = jsonwire::consume_number(num)
        if n != num.length() or err != nil {
            return fmt::errorf("cannot parse %q as JSON number: %w", val, strconv::err_syntax)
        }
    }
    return enc.write_value(val)
}

// Number.unmarshal_json_from implements `jsonv2::UnmarshalerFrom`.
export function (mutable n: &Number).unmarshal_json_from(mutable dec: &jsontext::Decoder) -> Error {
    let opts = dec.options()
    let (mutable stringify, _) = jsonv2::get_option(opts, jsonv2::stringify_numbers)
    {
        let (k, n) = dec.stack_index(dec.stack_depth())
        if k == '{' and n % 2 == 0 {
            stringify = true
        }
    }
    let (mutable val, err) = dec.read_value()
    if err != nil {
        return err
    }
    let val0 = val
    let k = val.kind()
    when k is {
        'n' => {
            {
                let (legacy, _) = jsonv2::get_option(opts, merge_with_legacy_semantics)
                if not legacy {
                    *n = ""
                }
            }
            return nil
        }
        '"' => {
            let verbatim = jsonwire::consume_simple_string(val) == val.length()
            val = jsonwire::unquote_may_copy(val, verbatim)
            {
                let (n, err) = jsonwire::consume_number(val)
                if n != val.length() or err != nil {
                    return &jsonv2::SemanticError {
                        json_kind: val0.kind(),
                        json_value: val0.clone(),
                        go_type: number_type,
                        err: strconv::err_syntax,
                    }
                }
            }
            *n = val as Number
            return nil
        }
        '0' => {
            if stringify {
                break
            }
            *n = val as Number
            return nil
        }
    }
    return &jsonv2::SemanticError { json_kind: k, go_type: number_type }
}

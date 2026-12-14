// Copyright 2020 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.
//go:build goexperiment.jsonv2

// Translated from go1.27.5 src/encoding/json/jsontext/value.go
module jsontext

import bytes
import errors
import io
import slices
import sync
import encoding.json.internal.jsonflags
import encoding.json.internal.jsonwire

// append_float appends src to dst as a JSON number per RFC 8259, section 6.
// Except for -0, which is formatted as -0 instead of 0,
// the output is identical to ECMA-262, 10th edition, section 7.1.12.1
// and (for 64-bit precision) identical to RFC 8785, section 3.2.2.3.
// The values NaN, +Inf, and -Inf will be represented as a JSON string
// with the values "NaN", "Infinity", and "-Infinity".
// Note that most JSON libraries and standards assume that JSON numbers
// are 64-bit floating-point numbers. As such, prefer using 64 bits
// of precision unless the recipient can know from other context
// that the encoded number uses 32 bits of precision.
export function append_float(dst: [byte], src: float, bits: integer) -> [byte] {
    if bits != 32 and bits != 64 {
        panic("illegal AppendFloat bit size")
    }
    return jsonwire::append_float(dst, src, bits)
}

// append_format formats the JSON value in src and appends it to dst
// according to the specified options.
// See `Value.format` for more details about the formatting behavior.
// The dst and src may overlap.
// If an error is reported, then the entirety of src is appended to dst.
export function append_format<Bytes: [byte] | string>(dst: [byte], src: Bytes, opts: [Options]...) -> ([byte], Error) {
    let mutable e = get_buffered_encoder(opts...)
    defer put_buffered_encoder(e)
    e.s.struct.flags.set(jsonflags::OMIT_TOP_LEVEL_NEWLINE | 1)
    {
        let err = e.s.write_value(src as Value)
        if err != nil {
            return (dst.extend(src), err)
        }
    }
    return (dst.extend(e.s.encode_buffer.buf), nil)
}

// Value represents a single raw JSON value, which may be one of the following:
// - a JSON literal (i.e., null, true, or false)
// - a JSON string (e.g., "hello, world!")
// - a JSON number (e.g., 123.456)
// - an entire JSON object (e.g., {"fizz":"buzz"} )
// - an entire JSON array (e.g., [1,2,3] )
// Value can represent entire array or object values, while `Token` cannot.
// Value may contain leading and/or trailing whitespace.
export type Value = [byte]

// Value.clone returns a copy of v.
export function (v: Value).clone() -> Value {
    return bytes::clone(v)
}

// Value.string returns the string formatting of v.
export function (v: Value).string() -> string {
    if v == nil {
        return "null"
    }
    return v as string
}

// Value.is_valid reports whether the raw JSON value is syntactically valid
// according to the specified options.
// By default (if no options are specified), it validates according to RFC 7493.
// It verifies whether the input is properly encoded as UTF-8,
// that escape sequences within strings decode to valid Unicode codepoints, and
// that all names in each object are unique.
// It does not verify whether numbers are representable within the limits
// of any common numeric type (e.g., float64, int64, or uint64).
// Relevant options include:
// - `allow_duplicate_names`
// - `allow_invalid_utf8`
// All other options are ignored.
export function (v: Value).is_valid(opts: [Options]...) -> boolean {
    let mutable d = get_buffered_decoder(v, opts...)
    defer put_buffered_decoder(d)
    let (_, err_val) = d.read_value()
    let (_, err_eof) = d.read_token()
    return err_val == nil and err_eof == io::eof
}

// Value.format formats the raw JSON value in place.
// By default (if no options are specified), it validates according to RFC 7493
// and produces the minimal JSON representation, where
// all whitespace is elided and JSON strings use the shortest encoding.
// Relevant options include:
// - `allow_duplicate_names`
// - `allow_invalid_utf8`
// - `escape_for_html`
// - `escape_for_js`
// - `preserve_raw_strings`
// - `canonicalize_raw_ints`
// - `canonicalize_raw_floats`
// - `reorder_raw_objects`
// - `space_after_colon`
// - `space_after_comma`
// - `multiline`
// - `with_indent`
// - `with_indent_prefix`
// All other options are ignored.
// It is guaranteed to succeed if the value is valid according to the same options.
// If the value is already formatted, then the buffer is not mutated.
export function (mutable v: &Value).format(opts: [Options]...) -> Error {
    return v.format_inner(opts, nil)
}

// Value.format_inner accepts two []Options to avoid the allocation of appending them together.
// It is equivalent to v.Format(append(opts1, opts2...)...).
function (mutable v: &Value).format_inner(opts1: [Options], opts2: [Options]) -> Error {
    let mutable e = get_buffered_encoder(opts1...)
    defer put_buffered_encoder(e)
    e.s.struct.join(opts2...)
    e.s.struct.flags.set(jsonflags::OMIT_TOP_LEVEL_NEWLINE | 1)
    {
        let err = e.s.write_value(*v)
        if err != nil {
            return err
        }
    }
    if not bytes::equal(*v, e.s.encode_buffer.buf) {
        *v = (*v)[..<0].extend(e.s.encode_buffer.buf)
    }
    return nil
}

// Value.compact removes all whitespace from the raw JSON value.
// It does not reformat JSON strings or numbers to use any other representation.
// To maximize the set of JSON values that can be formatted,
// it permits values with duplicate names and invalid UTF-8.
// Compact is equivalent to calling `Value.format` with the following options:
// - [AllowDuplicateNames](true)
// - [AllowInvalidUTF8](true)
// - [PreserveRawStrings](true)
// Any options specified by the caller are applied after the initial set
// and may deliberately override prior options.
export function (mutable v: &Value).compact(opts: [Options]...) -> Error {
    return v.format_inner([allow_duplicate_names(true), allow_invalid_utf8(true), preserve_raw_strings(true)], opts)
}

// Value.indent reformats the whitespace in the raw JSON value so that each element
// in a JSON object or array begins on an indented line according to the nesting.
// It does not reformat JSON strings or numbers to use any other representation.
// To maximize the set of JSON values that can be formatted,
// it permits values with duplicate names and invalid UTF-8.
// Indent is equivalent to calling `Value.format` with the following options:
// - [AllowDuplicateNames](true)
// - [AllowInvalidUTF8](true)
// - [PreserveRawStrings](true)
// - [Multiline](true)
// Any options specified by the caller are applied after the initial set
// and may deliberately override prior options.
export function (mutable v: &Value).indent(opts: [Options]...) -> Error {
    return v.format_inner([allow_duplicate_names(true), allow_invalid_utf8(true), preserve_raw_strings(true), multiline(true)], opts)
}

// Value.canonicalize canonicalizes the raw JSON value according to the
// JSON Canonicalization Scheme (JCS) as defined by RFC 8785.
// Canonicalization produces a JSON value with the same meaning as the original,
// but is stable in the sense that calling Canonicalize on a canonicalized
// value does nothing.
// JSON strings are formatted to use their minimal representation,
// JSON numbers are formatted as double precision numbers according
// to some stable serialization algorithm.
// JSON object members are sorted in ascending order by name.
// All whitespace is removed.
// Canonicalize is equivalent to calling `Value.format` with the following options:
// - [CanonicalizeRawInts](true)
// - [CanonicalizeRawFloats](true)
// - [ReorderRawObjects](true)
// Any options specified by the caller are applied after the initial set
// and may deliberately override prior options.
// Note that JCS treats all JSON numbers as IEEE 754 double precision numbers.
// Any numbers with precision beyond what is representable by that form
// will lose their precision when canonicalized. For example, integer values
// beyond ±2⁵³ will lose their precision. To preserve the original representation
// of JSON integers, additionally set `canonicalize_raw_ints` to false:
// v.Canonicalize(jsontext.CanonicalizeRawInts(false))
export function (mutable v: &Value).canonicalize(opts: [Options]...) -> Error {
    return v.format_inner([canonicalize_raw_ints(true), canonicalize_raw_floats(true), reorder_raw_objects(true)], opts)
}

// Value.marshal_json returns v as the JSON encoding of v.
// It performs no validation.
// If v is nil, then this returns a JSON null.
export function (v: Value).marshal_json() -> ([byte], Error) {
    if v == nil {
        return ("null" as [byte], nil)
    }
    return (v, nil)
}

// Value.unmarshal_json sets v as the JSON encoding of b.
// It stores a copy of the provided raw JSON input without any validation.
export function (mutable v: &Value).unmarshal_json(b: [byte]) -> Error {
    if v == nil {
        return errors::new("jsontext.Value: UnmarshalJSON on nil pointer")
    }
    *v = (*v)[..<0].extend(b)
    return nil
}

// Value.kind returns the starting token kind.
// For a valid value, this will never include `KIND_END_OBJECT` or `KIND_END_ARRAY`.
export function (v: Value).kind() -> Kind {
    {
        let v = v[jsonwire::consume_whitespace(v)..]
        if v.length() > 0 {
            return (v[0] as Kind).normalize()
        }
    }
    return INVALID_KIND
}

const COMMA_AND_WHITESPACE = ", \n\r\t"

struct ObjectMember {
    name: [byte],
    buffer: [byte],
}

export function (x: ObjectMember).compare(y: ObjectMember) -> integer {
    {
        let c = jsonwire::compare_utf16(x.name, y.name)
        if c != 0 {
            return c
        }
    }
    return jsonwire::compare_utf16(bytes::trim_left(x.buffer, COMMA_AND_WHITESPACE), bytes::trim_left(y.buffer, COMMA_AND_WHITESPACE))
}

let mutable object_member_pool = sync::Pool { new: function() -> any {
    return &([ObjectMember])::zero()
} }

function get_object_members() -> &[ObjectMember] {
    let mutable ns = assert_as<&[ObjectMember]>(object_member_pool.get())
    *ns = (*ns)[..<0]
    return ns
}

function put_object_members(ns: &[ObjectMember]) {
    if (*ns).capacity() < 1 << 10 {
        (*ns).clear()
        object_member_pool.put(ns)
    }
}

// must_reorder_objects reorders in-place all object members in a JSON value,
// which must be valid otherwise it panics.
function must_reorder_objects(b: [byte]) {
    let mutable e2 = get_buffered_encoder()
    defer put_buffered_encoder(e2)
    let mutable d = get_buffered_decoder(b)
    defer put_buffered_decoder(d)
    d.s.struct.flags.set(jsonflags::ALLOW_DUPLICATE_NAMES | jsonflags::ALLOW_INVALID_UTF8 | 1)
    must_reorder_objects_from_decoder(d, &e2.s.encode_buffer.buf)
}

// must_reorder_objects_from_decoder recursively reorders all object members in place
// according to the ordering specified in RFC 8785, section 3.2.3.
// Pre-conditions:
// - The value is valid (i.e., no decoder errors should ever occur).
// - Initial call is provided a Decoder reading from the start of v.
// Post-conditions:
// - Exactly one JSON value is read from the Decoder.
// - All fully-parsed JSON objects are reordered by directly moving
// the members in the value buffer.
// The runtime is approximately O(n·log(n)) + O(m·log(m)),
// where n is v.length() and m is the total number of object members.
function must_reorder_objects_from_decoder(mutable d: &Decoder, mutable scratch: &[byte]) {
    {
        let (tok, err) = d.read_token()
        when tok.kind() is {
            '{' => {
                let mutable members = get_object_members()
                defer put_object_members(members)
                let mutable prev_member = ObjectMember {}
                let mutable is_sorted = true
                let before_body = d.input_offset()
                while d.peek_kind() != '}' {
                    let before_name = d.input_offset()
                    let mutable flags: jsonwire::ValueFlags = 0
                    let (mutable name, _) = d.s.read_value(&flags)
                    name = jsonwire::unquote_may_copy(name, flags.is_verbatim())
                    must_reorder_objects_from_decoder(d, scratch)
                    let after_value = d.input_offset()
                    let curr_member = ObjectMember { name: name, buffer: d.s.decode_buffer.buf[before_name..<after_value] }
                    if is_sorted and (*members).length() > 0 {
                        is_sorted = ObjectMember::compare(prev_member, curr_member) < 0
                    }
                    *members = (*members).appending(curr_member)
                    prev_member = curr_member
                }
                let after_body = d.input_offset()
                d.read_token()
                if is_sorted {
                    return
                }
                let mutable first_buffer_before_sorting = (*members)[0].buffer
                slices::sort_func(*members, ObjectMember::compare)
                let first_buffer_after_sorting = (*members)[0].buffer
                let comma_and_whitespace_prefix = function(b: [byte]) -> [byte] {
                    return b[..<b.length() - bytes::trim_left(b, COMMA_AND_WHITESPACE).length()]
                }
                let mutable sorted = (*scratch)[..<0]
                for (i, member) in *members {
                    when {
                        i == 0 and &member.buffer[0] != &first_buffer_before_sorting[0] => {
                            sorted = sorted.extend(comma_and_whitespace_prefix(first_buffer_before_sorting))
                            sorted = sorted.extend(bytes::trim_left(member.buffer, COMMA_AND_WHITESPACE))
                        }
                        i != 0 and &member.buffer[0] == &first_buffer_before_sorting[0] => {
                            sorted = sorted.extend(comma_and_whitespace_prefix(first_buffer_after_sorting))
                            sorted = sorted.extend(bytes::trim_left(member.buffer, COMMA_AND_WHITESPACE))
                        }
                        _ => {
                            sorted = sorted.extend(member.buffer)
                        }
                    }
                }
                if (after_body - before_body) as integer != sorted.length() {
                    panic("BUG: length invariant violated")
                }
                d.s.decode_buffer.buf[before_body..<after_body].copy_from(sorted)
                if sorted.length() > (*scratch).length() {
                    *scratch = sorted
                }
            }
            '[' => {
                while d.peek_kind() != ']' {
                    must_reorder_objects_from_decoder(d, scratch)
                }
                d.read_token()
            }
            _ => {
                if err != nil {
                    panic("BUG: " + err.error())
                }
            }
        }
    }
}

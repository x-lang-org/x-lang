// Copyright 2009 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// X 0.0.3 — src/encoding/asn1/marshal.x
module asn1

import bytes
import errors
import fmt
import math.big
import reflect
import slices
import time
import unicode.utf8

let byte00_encoder: Encoder = 0x00 as ByteEncoder

let byte_ff_encoder: Encoder = 0xff as ByteEncoder

// Encoder represents an ASN.1 element that is waiting to be marshaled.
interface Encoder {
    function len() -> integer
    function encode(dst: [byte])
}

type ByteEncoder = byte

export function (c: ByteEncoder).len() -> integer {
    return 1
}

export function (c: ByteEncoder).encode(mutable dst: [byte]) {
    dst[0] = c as byte
}

type BytesEncoder = [byte]

export function (b: BytesEncoder).len() -> integer {
    return b.length()
}

export function (b: BytesEncoder).encode(dst: [byte]) {
    if dst.copy_from(b) != b.length() {
        panic("internal error")
    }
}

type StringEncoder = string

export function (s: StringEncoder).len() -> integer {
    return s.length()
}

export function (s: StringEncoder).encode(dst: [byte]) {
    if dst.copy_from(s) != s.length() {
        panic("internal error")
    }
}

type MultiEncoder = [Encoder]

export function (m: MultiEncoder).len() -> integer {
    let mutable size: integer = 0
    for e in m {
        size += e.len()
    }
    return size
}

export function (m: MultiEncoder).encode(dst: [byte]) {
    let mutable off: integer = 0
    for e in m {
        e.encode(dst[off..])
        off += e.len()
    }
}

type SetEncoder = [Encoder]

export function (s: SetEncoder).len() -> integer {
    let mutable size: integer = 0
    for e in s {
        size += e.len()
    }
    return size
}

export function (s: SetEncoder).encode(dst: [byte]) {
    let mutable l = ([[byte]])::with_length(s.length())
    for (i, e) in s {
        l[i] = ([byte])::with_length(e.len())
        e.encode(l[i])
    }
    slices::sort_func(l, bytes::compare)
    let mutable off: integer = 0
    for b in l {
        dst[off..].copy_from(b)
        off += b.length()
    }
}

struct TaggedEncoder {
    scratch: [byte; 8],
    tag: Encoder,
    body: Encoder,
}

export function (t: &TaggedEncoder).len() -> integer {
    return t.tag.len() + t.body.len()
}

export function (t: &TaggedEncoder).encode(dst: [byte]) {
    t.tag.encode(dst)
    t.body.encode(dst[t.tag.len()..])
}

type Int64Encoder = int64

export function (mutable i: Int64Encoder).len() -> integer {
    let mutable n = 1
    while i > 127 {
        n += 1
        i >>= 8
    }
    while i < -128 {
        n += 1
        i >>= 8
    }
    return n
}

export function (i: Int64Encoder).encode(mutable dst: [byte]) {
    let n = i.len()
    {
        let mutable j = 0
        while j < n {
            dst[j] = (i >> (((n - 1 - j) * 8) as uint)) as byte
            j += 1
        }
    }
}

function base128_int_length(n: int64) -> integer {
    if n == 0 {
        return 1
    }
    let mutable l = 0
    {
        let mutable i = n
        while i > 0 {
            l += 1
            i >>= 7
        }
    }
    return l
}

function append_base128_int(mutable dst: [byte], n: int64) -> [byte] {
    let l = base128_int_length(n)
    {
        let mutable i = l - 1
        while i >= 0 {
            let mutable o = (n >> ((i * 7) as uint)) as byte
            o &= 0x7f
            if i != 0 {
                o |= 0x80
            }
            dst = dst.appending(o)
            i -= 1
        }
    }
    return dst
}

function make_big_int(mutable n: &big::Int) -> (Encoder, Error) {
    if n == nil {
        return (nil, StructuralError { msg: "empty integer" })
    }
    if n.sign() < 0 {
        let mutable n_minus1 = (&big::Int {}).neg(n)
        n_minus1.sub(n_minus1, big_one)
        let mutable bytes = n_minus1.bytes()
        for i in 0..<bytes.length() {
            bytes[i] ^= 0xff
        }
        if bytes.length() == 0 or bytes[0] & 0x80 == 0 {
            return (([Encoder]) { byte_ff_encoder, bytes as BytesEncoder } as MultiEncoder, nil)
        }
        return (bytes as BytesEncoder, nil)
    } else if n.sign() == 0 {
        return (byte00_encoder, nil)
    } else {
        let bytes = n.bytes()
        if bytes.length() > 0 and bytes[0] & 0x80 != 0 {
            return (([Encoder]) { byte00_encoder, bytes as BytesEncoder } as MultiEncoder, nil)
        }
        return (bytes as BytesEncoder, nil)
    }
}

function append_length(mutable dst: [byte], i: integer) -> [byte] {
    let mutable n = length_length(i)
    while n > 0 {
        dst = dst.appending((i >> (((n - 1) * 8) as uint)) as byte)
        n -= 1
    }
    return dst
}

function length_length(mutable i: integer) -> integer {
    let mutable num_bytes: integer = 0
    num_bytes = 1
    while i > 255 {
        num_bytes += 1
        i >>= 8
    }
    return num_bytes
}

function append_tag_and_length(mutable dst: [byte], t: TagAndLength) -> [byte] {
    let mutable b = (t.class as uint8) << 6
    if t.is_compound {
        b |= 0x20
    }
    if t.tag >= 31 {
        b |= 0x1f
        dst = dst.appending(b)
        dst = append_base128_int(dst, t.tag as int64)
    } else {
        b |= t.tag as uint8
        dst = dst.appending(b)
    }
    if t.length >= 128 {
        let l = length_length(t.length)
        dst = dst.appending(0x80 | (l as byte))
        dst = append_length(dst, t.length)
    } else {
        dst = dst.appending(t.length as byte)
    }
    return dst
}

type BitStringEncoder = BitString

export function (b: BitStringEncoder).len() -> integer {
    return b.bytes.length() + 1
}

export function (b: BitStringEncoder).encode(mutable dst: [byte]) {
    dst[0] = ((8 - b.bit_length % 8) % 8) as byte
    if dst[1..].copy_from(b.bytes) != b.bytes.length() {
        panic("internal error")
    }
}

type OidEncoder = [integer]

export function (oid: OidEncoder).len() -> integer {
    let mutable l = base128_int_length((oid[0] * 40 + oid[1]) as int64)
    {
        let mutable i = 2
        while i < oid.length() {
            l += base128_int_length(oid[i] as int64)
            i += 1
        }
    }
    return l
}

export function (oid: OidEncoder).encode(mutable dst: [byte]) {
    dst = append_base128_int(dst[..<0], (oid[0] * 40 + oid[1]) as int64)
    {
        let mutable i = 2
        while i < oid.length() {
            dst = append_base128_int(dst, oid[i] as int64)
            i += 1
        }
    }
}

function make_object_identifier(oid: [integer]) -> (Encoder, Error) {
    if oid.length() < 2 or oid[0] > 2 or (oid[0] < 2 and oid[1] >= 40) {
        return (nil, StructuralError { msg: "invalid object identifier" })
    }
    return (oid as OidEncoder, nil)
}

function make_printable_string(s: string) -> (Encoder, Error) {
    {
        let mutable i = 0
        while i < s.length() {
            if not is_printable(s[i], ALLOW_ASTERISK, REJECT_AMPERSAND) {
                return (nil, StructuralError { msg: "PrintableString contains invalid character" })
            }
            i += 1
        }
    }
    return (s as StringEncoder, nil)
}

function make_ia5_string(s: string) -> (Encoder, Error) {
    {
        let mutable i = 0
        while i < s.length() {
            if s[i] > 127 {
                return (nil, StructuralError { msg: "IA5String contains invalid character" })
            }
            i += 1
        }
    }
    return (s as StringEncoder, nil)
}

function make_numeric_string(s: string) -> (Encoder, Error) {
    {
        let mutable i = 0
        while i < s.length() {
            if not is_numeric(s[i]) {
                return (nil, StructuralError { msg: "NumericString contains invalid character" })
            }
            i += 1
        }
    }
    return (s as StringEncoder, nil)
}

function make_utf8_string(s: string) -> Encoder {
    return s as StringEncoder
}

function append_two_digits(dst: [byte], v: integer) -> [byte] {
    return dst.appending_all([('0' + v / 10 % 10) as byte, ('0' + v % 10) as byte])
}

function append_four_digits(dst: [byte], v: integer) -> [byte] {
    return dst.appending_all([('0' + v / 1000 % 10) as byte, ('0' + v / 100 % 10) as byte, ('0' + v / 10 % 10) as byte, ('0' + v % 10) as byte])
}

function outside_utc_range(t: time::Time) -> boolean {
    let year = t.year()
    return year < 1950 or year >= 2050
}

function make_utc_time(t: time::Time) -> (Encoder, Error) {
    let mutable err: Error = nil
    let mutable dst = ([byte])::with_capacity(18)
    (dst, err) = append_utc_time(dst, t)
    if err != nil {
        return (nil, err)
    }
    return (dst as BytesEncoder, nil)
}

function make_generalized_time(t: time::Time) -> (Encoder, Error) {
    let mutable err: Error = nil
    let mutable dst = ([byte])::with_capacity(20)
    (dst, err) = append_generalized_time(dst, t)
    if err != nil {
        return (nil, err)
    }
    return (dst as BytesEncoder, nil)
}

function append_utc_time(mutable dst: [byte], t: time::Time) -> ([byte], Error) {
    let year = t.year()
    when {
        1950 <= year and year < 2000 => {
            dst = append_two_digits(dst, year - 1900)
        }
        2000 <= year and year < 2050 => {
            dst = append_two_digits(dst, year - 2000)
        }
        _ => {
            return (nil, StructuralError { msg: "cannot represent time as UTCTime" })
        }
    }
    return (append_time_common(dst, t), nil)
}

function append_generalized_time(mutable dst: [byte], t: time::Time) -> ([byte], Error) {
    let year = t.year()
    if year < 0 or year > 9999 {
        return (nil, StructuralError { msg: "cannot represent time as GeneralizedTime" })
    }
    dst = append_four_digits(dst, year)
    return (append_time_common(dst, t), nil)
}

function append_time_common(mutable dst: [byte], t: time::Time) -> [byte] {
    let (_, month, day) = t.date()
    dst = append_two_digits(dst, month as integer)
    dst = append_two_digits(dst, day)
    let (hour, min, sec) = t.clock()
    dst = append_two_digits(dst, hour)
    dst = append_two_digits(dst, min)
    dst = append_two_digits(dst, sec)
    let (_, offset) = t.zone()
    when {
        offset / 60 == 0 => {
            return dst.appending('Z')
        }
        offset > 0 => {
            dst = dst.appending('+')
        }
        offset < 0 => {
            dst = dst.appending('-')
        }
    }
    let mutable offset_minutes = offset / 60
    if offset_minutes < 0 {
        offset_minutes = -offset_minutes
    }
    dst = append_two_digits(dst, offset_minutes / 60)
    dst = append_two_digits(dst, offset_minutes % 60)
    return dst
}

function strip_tag_and_length(in: [byte]) -> [byte] {
    let (_, offset, err) = parse_tag_and_length(in, 0)
    if err != nil {
        return in
    }
    return in[offset..]
}

function make_body(value: reflect::Value, params: FieldParameters) -> (Encoder, Error) {
    let mutable err: Error = nil
    when value.type() is {
        flag_type => {
            return (nil as BytesEncoder, nil)
        }
        time_type => {
            let (t, _) = reflect::type_assert<time::Time>(value)
            if params.time_type == TAG_GENERALIZED_TIME or outside_utc_range(t) {
                return make_generalized_time(t)
            }
            return make_utc_time(t)
        }
        bit_string_type => {
            let (v, _) = reflect::type_assert<BitString>(value)
            return (v as BitStringEncoder, nil)
        }
        object_identifier_type => {
            let (v, _) = reflect::type_assert<ObjectIdentifier>(value)
            return make_object_identifier(v)
        }
        big_int_type => {
            let (v, _) = reflect::type_assert<&big::Int>(value)
            return make_big_int(v)
        }
    }
    {
        let v = value
        when v.kind() is {
            reflect::BOOL => {
                if v.bool() {
                    return (byte_ff_encoder, nil)
                }
                return (byte00_encoder, nil)
            }
            reflect::INT | reflect::INT8 | reflect::INT16 | reflect::INT32 | reflect::INT64 => {
                return (v.int() as Int64Encoder, nil)
            }
            reflect::STRUCT => {
                let t = v.type()
                {
                    let mutable i = 0
                    while i < t.num_field() {
                        if not t.field(i).is_exported() {
                            return (nil, StructuralError { msg: "struct contains unexported fields" })
                        }
                        i += 1
                    }
                }
                let mutable starting_field = 0
                let n = t.num_field()
                if n == 0 {
                    return (nil as BytesEncoder, nil)
                }
                if t.field(0).type == raw_contents_type {
                    let s = v.field(0)
                    if s.len() > 0 {
                        let bytes = s.bytes()
                        return (strip_tag_and_length(bytes) as BytesEncoder, nil)
                    }
                    starting_field = 1
                }
                {
                    let n1 = n - starting_field
                    when n1 is {
                        0 => {
                            return (nil as BytesEncoder, nil)
                        }
                        1 => {
                            return make_field(v.field(starting_field), parse_field_parameters(t.field(starting_field).tag.get("asn1")))
                        }
                        _ => {
                            let mutable m = ([Encoder])::with_length(n1)
                            {
                                let mutable i = 0
                                while i < n1 {
                                    (m[i], err) = make_field(v.field(i + starting_field), parse_field_parameters(t.field(i + starting_field).tag.get("asn1")))
                                    if err != nil {
                                        return (nil, err)
                                    }
                                    i += 1
                                }
                            }
                            return (m as MultiEncoder, nil)
                        }
                    }
                }
            }
            reflect::SLICE => {
                let slice_type = v.type()
                if slice_type.elem().kind() == reflect::UINT8 {
                    return (v.bytes() as BytesEncoder, nil)
                }
                let fp = FieldParameters {}
                {
                    let l = v.len()
                    when l is {
                        0 => {
                            return (nil as BytesEncoder, nil)
                        }
                        1 => {
                            return make_field(v.index(0), fp)
                        }
                        _ => {
                            let mutable m = ([Encoder])::with_length(l)
                            {
                                let mutable i = 0
                                while i < l {
                                    (m[i], err) = make_field(v.index(i), fp)
                                    if err != nil {
                                        return (nil, err)
                                    }
                                    i += 1
                                }
                            }
                            if params.set {
                                return (m as SetEncoder, nil)
                            }
                            return (m as MultiEncoder, nil)
                        }
                    }
                }
            }
            reflect::STRING => {
                when params.string_type is {
                    TAG_IA5_STRING => {
                        return make_ia5_string(v.string())
                    }
                    TAG_PRINTABLE_STRING => {
                        return make_printable_string(v.string())
                    }
                    TAG_NUMERIC_STRING => {
                        return make_numeric_string(v.string())
                    }
                    _ => {
                        return (make_utf8_string(v.string()), nil)
                    }
                }
            }
        }
    }
    return (nil, StructuralError { msg: "unknown Go type" })
}

function make_field(v: reflect::Value, mutable params: FieldParameters) -> (Encoder, Error) {
    let mutable err: Error = nil
    if not v.is_valid() {
        return (nil, fmt::errorf("asn1: cannot marshal nil value"))
    }
    if v.kind() == reflect::INTERFACE and v.type().num_method() == 0 {
        return make_field(v.elem(), params)
    }
    if v.kind() == reflect::SLICE and v.len() == 0 and params.omit_empty {
        return (nil as BytesEncoder, nil)
    }
    if params.optional and params.default_value != nil and can_have_default_value(v.kind()) {
        let default_value = reflect::new(v.type()).elem()
        default_value.set_int(*params.default_value)
        if reflect::deep_equal(v.interface(), default_value.interface()) {
            return (nil as BytesEncoder, nil)
        }
    }
    if params.optional and params.default_value == nil {
        if reflect::deep_equal(v.interface(), reflect::zero(v.type()).interface()) {
            return (nil as BytesEncoder, nil)
        }
    }
    if v.type() == raw_value_type {
        let (rv, _) = reflect::type_assert<RawValue>(v)
        if rv.full_bytes.length() != 0 {
            return (rv.full_bytes as BytesEncoder, nil)
        }
        let mutable t = &TaggedEncoder {}
        t.tag = append_tag_and_length(t.scratch[..<0], TagAndLength { class: rv.class, tag: rv.tag, length: rv.bytes.length(), is_compound: rv.is_compound }) as BytesEncoder
        t.body = rv.bytes as BytesEncoder
        return (t, nil)
    }
    let (match_any, mutable tag, is_compound, ok) = get_universal_type(v.type())
    if not ok or match_any {
        return (nil, StructuralError { msg: fmt::sprintf("unknown Go type: %v", v.type()) })
    }
    if params.time_type != 0 and tag != TAG_UTC_TIME {
        return (nil, StructuralError { msg: "explicit time type given to non-time member" })
    }
    if params.string_type != 0 and tag != TAG_PRINTABLE_STRING {
        return (nil, StructuralError { msg: "explicit string type given to non-string member" })
    }
    when tag is {
        TAG_PRINTABLE_STRING => {
            if params.string_type == 0 {
                for r in v.string() {
                    if r >= utf8::RUNE_SELF or not is_printable(r as byte, REJECT_ASTERISK, REJECT_AMPERSAND) {
                        if not utf8::valid_string(v.string()) {
                            return (nil, errors::new("asn1: string not valid UTF-8"))
                        }
                        tag = TAG_UTF8_STRING
                        break
                    }
                }
            } else {
                tag = params.string_type
            }
        }
        TAG_UTC_TIME => {
            let (t, _) = reflect::type_assert<time::Time>(v)
            if params.time_type == TAG_GENERALIZED_TIME or outside_utc_range(t) {
                tag = TAG_GENERALIZED_TIME
            }
        }
    }
    if params.set {
        if tag != TAG_SEQUENCE {
            return (nil, StructuralError { msg: "non sequence tagged as set" })
        }
        tag = TAG_SET
    }
    if tag == TAG_SET and not params.set {
        params.set = true
    }
    let mutable t = &TaggedEncoder {}
    (t.body, err) = make_body(v, params)
    if err != nil {
        return (nil, err)
    }
    let body_len = t.body.len()
    let mutable class_val = CLASS_UNIVERSAL
    if params.tag != nil {
        if params.application {
            class_val = CLASS_APPLICATION
        } else if params.private {
            class_val = CLASS_PRIVATE
        } else {
            class_val = CLASS_CONTEXT_SPECIFIC
        }
        if params.explicit {
            t.tag = append_tag_and_length(t.scratch[..<0], TagAndLength { class: CLASS_UNIVERSAL, tag: tag, length: body_len, is_compound: is_compound }) as BytesEncoder
            let mutable tt = &TaggedEncoder {}
            tt.body = t
            tt.tag = append_tag_and_length(tt.scratch[..<0], TagAndLength { class: class_val, tag: *params.tag, length: body_len + t.tag.len(), is_compound: true }) as BytesEncoder
            return (tt, nil)
        }
        tag = *params.tag
    }
    t.tag = append_tag_and_length(t.scratch[..<0], TagAndLength { class: class_val, tag: tag, length: body_len, is_compound: is_compound }) as BytesEncoder
    return (t, nil)
}

// marshal returns the ASN.1 encoding of val.
// In addition to the struct tags recognized by Unmarshal, the following can be
// used:
// ia5:         causes strings to be marshaled as ASN.1, IA5String values
// omitempty:   causes empty slices to be skipped
// printable:   causes strings to be marshaled as ASN.1, PrintableString values
// utf8:        causes strings to be marshaled as ASN.1, UTF8String values
// numeric:     causes strings to be marshaled as ASN.1, NumericString values
// utc:         causes time.Time to be marshaled as ASN.1, UTCTime values
// generalized: causes time.Time to be marshaled as ASN.1, GeneralizedTime values
export function marshal(val: any) -> ([byte], Error) {
    return marshal_with_params(val, "")
}

// marshal_with_params allows field parameters to be specified for the
// top-level element. The form of the params is the same as the field tags.
export function marshal_with_params(val: any, params: string) -> ([byte], Error) {
    let (e, err) = make_field(reflect::value_of(val), parse_field_parameters(params))
    if err != nil {
        return (nil, err)
    }
    let b = ([byte])::with_length(e.len())
    e.encode(b)
    return (b, nil)
}

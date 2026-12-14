// Copyright 2009 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.
// Package asn1 implements parsing of DER-encoded ASN.1 data structures,
// as defined in ITU-T Rec X.690.
//
// See also “A Layman's Guide to a Subset of ASN.1, BER, and DER,”
// http://luca.ntop.org/Teaching/Appunti/asn1.html.

// Translated from go1.27.5 src/encoding/asn1/asn1.go
module asn1

import errors
import fmt
import internal.saferio
import math
import math.big
import reflect
import runtime
import slices
import strconv
import strings
import time
import unicode.utf16
import unicode.utf8

// A StructuralError suggests that the ASN.1 data is valid, but the Go type
// which is receiving it doesn't match.
export struct StructuralError {
    export msg: string,
}

export function (e: StructuralError).error() -> string {
    return "asn1: structure error: " + e.msg
}

// A SyntaxError suggests that the ASN.1 data is invalid.
export struct SyntaxError {
    export msg: string,
}

export function (e: SyntaxError).error() -> string {
    return "asn1: syntax error: " + e.msg
}

function parse_bool(bytes: [byte]) -> (boolean, Error) {
    let mutable ret: boolean = false
    let mutable err: Error = nil
    if bytes.length() != 1 {
        err = SyntaxError { msg: "invalid boolean" }
        return (ret, err)
    }
    when bytes[0] is {
        0 => {
            ret = false
        }
        0xff => {
            ret = true
        }
        _ => {
            err = SyntaxError { msg: "invalid boolean" }
        }
    }
    return (ret, err)
}

// check_integer returns nil if the given bytes are a valid DER-encoded
// INTEGER and an error otherwise.
function check_integer(bytes: [byte]) -> Error {
    if bytes.length() == 0 {
        return StructuralError { msg: "empty integer" }
    }
    if bytes.length() == 1 {
        return nil
    }
    if (bytes[0] == 0 and bytes[1] & 0x80 == 0) or (bytes[0] == 0xff and bytes[1] & 0x80 == 0x80) {
        return StructuralError { msg: "integer not minimally-encoded" }
    }
    return nil
}

// parse_int64 treats the given bytes as a big-endian, signed integer and
// returns the result.
function parse_int64(bytes: [byte]) -> (int64, Error) {
    let mutable ret: int64 = 0
    let mutable err: Error = nil
    err = check_integer(bytes)
    if err != nil {
        return (ret, err)
    }
    if bytes.length() > 8 {
        err = StructuralError { msg: "integer too large" }
        return (ret, err)
    }
    {
        let mutable bytes_read = 0
        while bytes_read < bytes.length() {
            ret <<= 8
            ret |= bytes[bytes_read] as int64
            bytes_read += 1
        }
    }
    ret <<= 64 - (bytes.length() as uint8) * 8
    ret >>= 64 - (bytes.length() as uint8) * 8
    return (ret, err)
}

// parse_int32 treats the given bytes as a big-endian, signed integer and returns
// the result.
function parse_int32(bytes: [byte]) -> (int32, Error) {
    {
        let err = check_integer(bytes)
        if err != nil {
            return (0, err)
        }
    }
    let (ret64, err) = parse_int64(bytes)
    if err != nil {
        return (0, err)
    }
    if ret64 != ret64 as int32 as int64 {
        return (0, StructuralError { msg: "integer too large" })
    }
    return (ret64 as int32, nil)
}

let big_one = big::new_int(1)

// parse_big_int treats the given bytes as a big-endian, signed integer and returns
// the result.
function parse_big_int(bytes: [byte]) -> (&big::Int, Error) {
    {
        let err = check_integer(bytes)
        if err != nil {
            return (nil, err)
        }
    }
    let mutable ret = &big::Int {}
    if bytes.length() > 0 and bytes[0] & 0x80 == 0x80 {
        let mutable not_bytes = ([byte])::with_length(bytes.length())
        for i in 0..<not_bytes.length() {
            not_bytes[i] = ~bytes[i]
        }
        ret.set_bytes(not_bytes)
        ret.add(ret, big_one)
        ret.neg(ret)
        return (ret, nil)
    }
    ret.set_bytes(bytes)
    return (ret, nil)
}

// BitString is the structure to use when you want an ASN.1 BIT STRING type. A
// bit string is padded up to the nearest byte in memory and the number of
// valid bits is recorded. Padding bits will be zero.
export struct BitString {
    export bytes: [byte],
    export bit_length: integer,
}

// BitString.at returns the bit at the given index. If the index is out of range it
// returns 0.
export function (b: BitString).at(i: integer) -> integer {
    if i < 0 or i >= b.bit_length {
        return 0
    }
    let x = i / 8
    let y = 7 - ((i % 8) as uint)
    return ((b.bytes[x] >> y) as integer) & 1
}

// BitString.right_align returns a slice where the padding bits are at the beginning. The
// slice may share memory with the BitString.
export function (b: BitString).right_align() -> [byte] {
    let shift = (8 - b.bit_length % 8) as uint
    if shift == 8 or b.bytes.length() == 0 {
        return b.bytes
    }
    let mutable a = ([byte])::with_length(b.bytes.length())
    a[0] = b.bytes[0] >> shift
    {
        let mutable i = 1
        while i < b.bytes.length() {
            a[i] = b.bytes[i - 1] << (8 - shift)
            a[i] |= b.bytes[i] >> shift
            i += 1
        }
    }
    return a
}

// parse_bit_string parses an ASN.1 bit string from the given byte slice and returns it.
function parse_bit_string(bytes: [byte]) -> (BitString, Error) {
    let mutable ret = BitString {}
    let mutable err: Error = nil
    if bytes.length() == 0 {
        err = SyntaxError { msg: "zero length BIT STRING" }
        return (ret, err)
    }
    let padding_bits = bytes[0] as integer
    if padding_bits > 7 or (bytes.length() == 1 and padding_bits > 0) or bytes[bytes.length() - 1] & ((1 << bytes[0]) - 1) != 0 {
        err = SyntaxError { msg: "invalid padding bits in BIT STRING" }
        return (ret, err)
    }
    ret.bit_length = (bytes.length() - 1) * 8 - padding_bits
    ret.bytes = bytes[1..]
    return (ret, err)
}

// null_raw_value is a `RawValue` with its Tag set to the ASN.1 NULL type tag (5).
export let null_raw_value = RawValue { tag: TAG_NULL }

// null_bytes contains bytes representing the DER-encoded ASN.1 NULL type.
export let null_bytes: [byte] = [TAG_NULL, 0]

// An ObjectIdentifier represents an ASN.1 OBJECT IDENTIFIER.
export type ObjectIdentifier = [integer]

// ObjectIdentifier.equal reports whether oi and other represent the same identifier.
export function (oi: ObjectIdentifier).equal(other: ObjectIdentifier) -> boolean {
    return slices::equal(oi, other)
}

export function (oi: ObjectIdentifier).string() -> string {
    let mutable s = strings::Builder {}
    s.grow(32)
    let buf = ([byte])::with_capacity(19)
    for (i, v) in oi {
        if i > 0 {
            s.write_byte('.')
        }
        s.write(strconv::append_int(buf, v as int64, 10))
    }
    return s.string()
}

// parse_object_identifier parses an OBJECT IDENTIFIER from the given bytes and
// returns it. An object identifier is a sequence of variable length integers
// that are assigned in a hierarchy.
function parse_object_identifier(bytes: [byte]) -> (ObjectIdentifier, Error) {
    let mutable s: ObjectIdentifier = nil
    let mutable err: Error = nil
    if bytes.length() == 0 {
        err = SyntaxError { msg: "zero length OBJECT IDENTIFIER" }
        return (s, err)
    }
    s = ([integer])::with_length(bytes.length() + 1)
    let mutable v: integer = 0
    let mutable offset: integer = 0
    (v, offset, err) = parse_base128_int(bytes, 0)
    if err != nil {
        return (s, err)
    }
    if v < 80 {
        s[0] = v / 40
        s[1] = v % 40
    } else {
        s[0] = 2
        s[1] = v - 80
    }
    let mutable i = 2
    while offset < bytes.length() {
        (v, offset, err) = parse_base128_int(bytes, offset)
        if err != nil {
            return (s, err)
        }
        s[i] = v
        i += 1
    }
    s = s[0..<i]
    return (s, err)
}

// An Enumerated is represented as a plain int.
export type Enumerated = integer

// A Flag accepts any data and is set to true if present.
export type Flag = boolean

// parse_base128_int parses a base-128 encoded int from the given offset in the
// given byte slice. It returns the value and the new offset.
function parse_base128_int(bytes: [byte], init_offset: integer) -> (integer, integer, Error) {
    let mutable ret: integer = 0
    let mutable offset: integer = 0
    let mutable err: Error = nil
    offset = init_offset
    let mutable ret64: int64 = 0
    {
        let mutable shifted = 0
        while offset < bytes.length() {
            if shifted == 5 {
                err = StructuralError { msg: "base 128 integer too large" }
                return (ret, offset, err)
            }
            ret64 <<= 7
            let b = bytes[offset]
            if shifted == 0 and b == 0x80 {
                err = SyntaxError { msg: "integer is not minimally encoded" }
                return (ret, offset, err)
            }
            ret64 |= (b & 0x7f) as int64
            offset += 1
            if b & 0x80 == 0 {
                ret = ret64 as integer
                if ret64 > math::MAX_INT32 {
                    err = StructuralError { msg: "base 128 integer too large" }
                }
                return (ret, offset, err)
            }
            shifted += 1
        }
    }
    err = SyntaxError { msg: "truncated base 128 integer" }
    return (ret, offset, err)
}

function parse_utc_time(bytes: [byte]) -> (time::Time, Error) {
    let mutable ret = time::Time {}
    let mutable err: Error = nil
    let s = bytes as string
    let mutable format_str = "0601021504Z0700"
    (ret, err) = time::parse(format_str, s)
    if err != nil {
        format_str = "060102150405Z0700"
        (ret, err) = time::parse(format_str, s)
    }
    if err != nil {
        return (ret, err)
    }
    {
        let serialized = ret.format(format_str)
        if serialized != s {
            err = fmt::errorf("asn1: time did not serialize back to the original value and may be invalid: given %q, but serialized as %q", s, serialized)
            return (ret, err)
        }
    }
    if ret.year() >= 2050 {
        ret = ret.add_date(-100, 0, 0)
    }
    return (ret, err)
}

// parse_generalized_time parses the GeneralizedTime from the given byte slice
// and returns the resulting time.
function parse_generalized_time(bytes: [byte]) -> (time::Time, Error) {
    let mutable ret = time::Time {}
    let mutable err: Error = nil
    const FORMAT_STR = "20060102150405.999999999Z0700"
    let s = bytes as string
    {
        (ret, err) = time::parse(FORMAT_STR, s)
        if err != nil {
            return (ret, err)
        }
    }
    {
        let serialized = ret.format(FORMAT_STR)
        if serialized != s {
            err = fmt::errorf("asn1: time did not serialize back to the original value and may be invalid: given %q, but serialized as %q", s, serialized)
        }
    }
    return (ret, err)
}

// parse_numeric_string parses an ASN.1 NumericString from the given byte array
// and returns it.
function parse_numeric_string(bytes: [byte]) -> (string, Error) {
    for b in bytes {
        if not is_numeric(b) {
            return ("", SyntaxError { msg: "NumericString contains invalid character" })
        }
    }
    return (bytes as string, nil)
}

// is_numeric reports whether the given b is in the ASN.1 NumericString set.
function is_numeric(b: byte) -> boolean {
    return ('0' <= b and b <= '9') or b == ' '
}

// parse_printable_string parses an ASN.1 PrintableString from the given byte
// array and returns it.
function parse_printable_string(bytes: [byte]) -> (string, Error) {
    let mutable ret: string = ""
    let mutable err: Error = nil
    for b in bytes {
        if not is_printable(b, ALLOW_ASTERISK, ALLOW_AMPERSAND) {
            err = SyntaxError { msg: "PrintableString contains invalid character" }
            return (ret, err)
        }
    }
    ret = bytes as string
    return (ret, err)
}

type AsteriskFlag = boolean

type AmpersandFlag = boolean

const ALLOW_ASTERISK: AsteriskFlag = true

const REJECT_ASTERISK: AsteriskFlag = false

const ALLOW_AMPERSAND: AmpersandFlag = true

const REJECT_AMPERSAND: AmpersandFlag = false

// is_printable reports whether the given b is in the ASN.1 PrintableString set.
// If asterisk is allowAsterisk then '*' is also allowed, reflecting existing
// practice. If ampersand is allowAmpersand then '&' is allowed as well.
function is_printable(b: byte, asterisk: AsteriskFlag, ampersand: AmpersandFlag) -> boolean {
    return ('a' <= b and b <= 'z') or ('A' <= b and b <= 'Z') or ('0' <= b and b <= '9') or ('\'' <= b and b <= ')') or ('+' <= b and b <= '/') or b == ' ' or b == ':' or b == '=' or b == '?' or (asterisk as boolean and b == '*') or (ampersand as boolean and b == '&')
}

// parse_ia5_string parses an ASN.1 IA5String (ASCII string) from the given
// byte slice and returns it.
function parse_ia5_string(bytes: [byte]) -> (string, Error) {
    let mutable ret: string = ""
    let mutable err: Error = nil
    for b in bytes {
        if b >= utf8::RUNE_SELF {
            err = SyntaxError { msg: "IA5String contains invalid character" }
            return (ret, err)
        }
    }
    ret = bytes as string
    return (ret, err)
}

// parse_t61_string parses an ASN.1 T61String (8-bit clean string) from the given
// byte slice and returns it.
function parse_t61_string(bytes: [byte]) -> (string, Error) {
    let mutable buf = ([byte])::with_capacity(bytes.length())
    for v in bytes {
        buf = utf8::append_rune(buf, v as character)
    }
    return (buf as string, nil)
}

// parse_utf8_string parses an ASN.1 UTF8String (raw UTF-8) from the given byte
// array and returns it.
function parse_utf8_string(bytes: [byte]) -> (string, Error) {
    if not utf8::valid(bytes) {
        return ("", errors::new("asn1: invalid UTF-8 string"))
    }
    return (bytes as string, nil)
}

// parse_bmp_string parses an ASN.1 BMPString (Basic Multilingual Plane of
// ISO/IEC/ITU 10646-1) from the given byte slice and returns it.
function parse_bmp_string(mutable bmp_string: [byte]) -> (string, Error) {
    if bmp_string.length() % 2 != 0 {
        return ("", errors::new("invalid BMPString"))
    }
    {
        let l = bmp_string.length()
        if l >= 2 and bmp_string[l - 1] == 0 and bmp_string[l - 2] == 0 {
            bmp_string = bmp_string[..<l - 2]
        }
    }
    let mutable s = ([uint16])::with_capacity(bmp_string.length() / 2)
    while bmp_string.length() > 0 {
        let point = ((bmp_string[0] as uint16) << 8) + (bmp_string[1] as uint16)
        if point == 0xfffe or point == 0xffff or (point >= 0xfdd0 and point <= 0xfdef) or (point >= 0xd800 and point <= 0xdfff) {
            return ("", errors::new("invalid BMPString"))
        }
        s = s.appending(point)
        bmp_string = bmp_string[2..]
    }
    return (utf16::decode(s) as string, nil)
}

// A RawValue represents an undecoded ASN.1 object.
export struct RawValue {
    export class: integer,
    export tag: integer,
    export is_compound: boolean,
    export bytes: [byte],
    export full_bytes: [byte],
}

// RawContent is used to signal that the undecoded, DER data needs to be
// preserved for a struct. To use it, the first field of the struct must have
// this type. It's an error for any of the other fields to have this type.
export type RawContent = [byte]

// parse_tag_and_length parses an ASN.1 tag and length pair from the given offset
// into a byte slice. It returns the parsed data and the new offset. SET and
// SET OF (tag 17) are mapped to SEQUENCE and SEQUENCE OF (tag 16) since we
// don't distinguish between ordered and unordered objects in this code.
function parse_tag_and_length(bytes: [byte], init_offset: integer) -> (TagAndLength, integer, Error) {
    let mutable ret = TagAndLength {}
    let mutable offset: integer = 0
    let mutable err: Error = nil
    offset = init_offset
    if offset >= bytes.length() {
        err = errors::new("asn1: internal error in parseTagAndLength")
        return (ret, offset, err)
    }
    let mutable b = bytes[offset]
    offset += 1
    ret.class = (b >> 6) as integer
    ret.is_compound = b & 0x20 == 0x20
    ret.tag = (b & 0x1f) as integer
    if ret.tag == 0x1f {
        (ret.tag, offset, err) = parse_base128_int(bytes, offset)
        if err != nil {
            return (ret, offset, err)
        }
        if ret.tag < 0x1f {
            err = SyntaxError { msg: "non-minimal tag" }
            return (ret, offset, err)
        }
    }
    if offset >= bytes.length() {
        err = SyntaxError { msg: "truncated tag or length" }
        return (ret, offset, err)
    }
    b = bytes[offset]
    offset += 1
    if b & 0x80 == 0 {
        ret.length = (b & 0x7f) as integer
    } else {
        let num_bytes = (b & 0x7f) as integer
        if num_bytes == 0 {
            err = SyntaxError { msg: "indefinite length found (not DER)" }
            return (ret, offset, err)
        }
        ret.length = 0
        {
            let mutable i = 0
            while i < num_bytes {
                if offset >= bytes.length() {
                    err = SyntaxError { msg: "truncated tag or length" }
                    return (ret, offset, err)
                }
                b = bytes[offset]
                offset += 1
                if ret.length >= 1 << 23 {
                    err = StructuralError { msg: "length too large" }
                    return (ret, offset, err)
                }
                ret.length <<= 8
                ret.length |= b as integer
                if ret.length == 0 {
                    err = StructuralError { msg: "superfluous leading zeros in length" }
                    return (ret, offset, err)
                }
                i += 1
            }
        }
        if ret.length < 0x80 {
            err = StructuralError { msg: "non-minimal length" }
            return (ret, offset, err)
        }
    }
    return (ret, offset, err)
}

// parse_sequence_of is used for SEQUENCE OF and SET OF values. It tries to parse
// a number of ASN.1 values from the given byte slice and returns them as a
// slice of Go values of the given type.
function parse_sequence_of(bytes: [byte], slice_type: reflect::Type, elem_type: reflect::Type, depth: integer) -> (reflect::Value, Error) {
    let mutable ret = reflect::Value {}
    let mutable err: Error = nil
    let (match_any, expected_tag, compound_type, ok) = get_universal_type(elem_type)
    if not ok {
        err = StructuralError { msg: "unknown Go type for slice" }
        return (ret, err)
    }
    let mutable num_elements = 0
    {
        let mutable offset = 0
        while offset < bytes.length() {
            let mutable t = TagAndLength {}
            (t, offset, err) = parse_tag_and_length(bytes, offset)
            if err != nil {
                return (ret, err)
            }
            when t.tag is {
                TAG_IA5_STRING | TAG_GENERAL_STRING | TAG_T61_STRING | TAG_UTF8_STRING | TAG_NUMERIC_STRING | TAG_BMP_STRING => {
                    t.tag = TAG_PRINTABLE_STRING
                }
                TAG_GENERALIZED_TIME | TAG_UTC_TIME => {
                    t.tag = TAG_UTC_TIME
                }
            }
            if not match_any and (t.class != CLASS_UNIVERSAL or t.is_compound != compound_type or t.tag != expected_tag) {
                err = StructuralError { msg: "sequence tag mismatch" }
                return (ret, err)
            }
            if invalid_length(offset, t.length, bytes.length()) {
                err = SyntaxError { msg: "truncated sequence" }
                return (ret, err)
            }
            offset += t.length
            num_elements += 1
        }
    }
    let elem_size = elem_type.size() as uint64
    let safe_cap = saferio::slice_cap_with_size(elem_size, num_elements as uint64)
    if safe_cap < 0 {
        err = SyntaxError { msg: fmt::sprintf("%s slice too big: %d elements of %d bytes", elem_type.kind(), num_elements, elem_size) }
        return (ret, err)
    }
    ret = reflect::make_slice(slice_type, 0, safe_cap)
    let params = FieldParameters {}
    let mutable offset = 0
    {
        let mutable i = 0
        while i < num_elements {
            ret = reflect::append(ret, reflect::zero(elem_type))
            (offset, err) = parse_field(ret.index(i), bytes, offset, params, depth)
            if err != nil {
                return (ret, err)
            }
            i += 1
        }
    }
    return (ret, err)
}

let bit_string_type = reflect::type_for<BitString>()

let object_identifier_type = reflect::type_for<ObjectIdentifier>()

let enumerated_type = reflect::type_for<Enumerated>()

let flag_type = reflect::type_for<Flag>()

let time_type = reflect::type_for<time::Time>()

let raw_value_type = reflect::type_for<RawValue>()

let raw_contents_type = reflect::type_for<RawContent>()

let big_int_type = reflect::type_for<&big::Int>()

// invalid_length reports whether offset + length > sliceLength, or if the
// addition would overflow.
function invalid_length(offset: integer, length: integer, slice_length: integer) -> boolean {
    return offset + length < offset or offset + length > slice_length
}

// parse_field is the main parsing function. Given a byte slice and an offset
// into the array, it will try to parse a suitable ASN.1 value out and store it
// in the given Value.
function parse_field(v: reflect::Value, bytes: [byte], init_offset: integer, params: FieldParameters, mutable depth: integer) -> (integer, Error) {
    let mutable offset: integer = 0
    let mutable err: Error = nil
    depth += 1
    const MAX_DECODE_DEPTH = 10000
    const MAX_DECODE_DEPTH_WASM = 5000
    if depth > MAX_DECODE_DEPTH or (runtime::GOARCH == "wasm" and depth > MAX_DECODE_DEPTH_WASM) {
        return (init_offset, StructuralError { msg: "nesting depth exceeded" })
    }
    offset = init_offset
    let field_type = v.type()
    if offset == bytes.length() {
        if not set_default_value(v, params) {
            err = SyntaxError { msg: "sequence truncated" }
        }
        return (offset, err)
    }
    {
        let iface_type = field_type
        if iface_type.kind() == reflect::INTERFACE and iface_type.num_method() == 0 {
            let mutable t = TagAndLength {}
            (t, offset, err) = parse_tag_and_length(bytes, offset)
            if err != nil {
                return (offset, err)
            }
            if invalid_length(offset, t.length, bytes.length()) {
                err = SyntaxError { msg: "data truncated" }
                return (offset, err)
            }
            let mutable result: any = nil
            if not t.is_compound and t.class == CLASS_UNIVERSAL {
                let inner_bytes = bytes[offset..<offset + t.length]
                when t.tag is {
                    TAG_BOOLEAN => {
                        (result, err) = parse_bool(inner_bytes)
                    }
                    TAG_PRINTABLE_STRING => {
                        (result, err) = parse_printable_string(inner_bytes)
                    }
                    TAG_NUMERIC_STRING => {
                        (result, err) = parse_numeric_string(inner_bytes)
                    }
                    TAG_IA5_STRING => {
                        (result, err) = parse_ia5_string(inner_bytes)
                    }
                    TAG_T61_STRING => {
                        (result, err) = parse_t61_string(inner_bytes)
                    }
                    TAG_UTF8_STRING => {
                        (result, err) = parse_utf8_string(inner_bytes)
                    }
                    TAG_INTEGER => {
                        (result, err) = parse_int64(inner_bytes)
                    }
                    TAG_BIT_STRING => {
                        (result, err) = parse_bit_string(inner_bytes)
                    }
                    TAG_OID => {
                        (result, err) = parse_object_identifier(inner_bytes)
                    }
                    TAG_UTC_TIME => {
                        (result, err) = parse_utc_time(inner_bytes)
                    }
                    TAG_GENERALIZED_TIME => {
                        (result, err) = parse_generalized_time(inner_bytes)
                    }
                    TAG_OCTET_STRING => {
                        result = inner_bytes
                    }
                    TAG_BMP_STRING => {
                        (result, err) = parse_bmp_string(inner_bytes)
                    }
                    _ => {
                    }
                }
            }
            offset += t.length
            if err != nil {
                return (offset, err)
            }
            if result != nil {
                v.set(reflect::value_of(result))
            }
            return (offset, err)
        }
    }
    let mutable t = TagAndLength {}
    (t, offset, err) = parse_tag_and_length(bytes, offset)
    if err != nil {
        return (offset, err)
    }
    if params.explicit {
        let mutable expected_class = CLASS_CONTEXT_SPECIFIC
        if params.application {
            expected_class = CLASS_APPLICATION
        }
        if offset == bytes.length() {
            err = StructuralError { msg: "explicit tag has no child" }
            return (offset, err)
        }
        if t.class == expected_class and t.tag == *params.tag and (t.length == 0 or t.is_compound) {
            if field_type == raw_value_type {
            } else if t.length > 0 {
                (t, offset, err) = parse_tag_and_length(bytes, offset)
                if err != nil {
                    return (offset, err)
                }
            } else {
                if field_type != flag_type {
                    err = StructuralError { msg: "zero length explicit tag was not an asn1.Flag" }
                    return (offset, err)
                }
                v.set_bool(true)
                return (offset, err)
            }
        } else {
            let ok = set_default_value(v, params)
            if ok {
                offset = init_offset
            } else {
                err = StructuralError { msg: "explicitly tagged member didn't match" }
            }
            return (offset, err)
        }
    }
    let (match_any, mutable universal_tag, compound_type, ok1) = get_universal_type(field_type)
    if not ok1 {
        err = StructuralError { msg: fmt::sprintf("unknown Go type: %v", field_type) }
        return (offset, err)
    }
    if universal_tag == TAG_PRINTABLE_STRING {
        if t.class == CLASS_UNIVERSAL {
            when t.tag is {
                TAG_IA5_STRING | TAG_GENERAL_STRING | TAG_T61_STRING | TAG_UTF8_STRING | TAG_NUMERIC_STRING | TAG_BMP_STRING => {
                    universal_tag = t.tag
                }
            }
        } else if params.string_type != 0 {
            universal_tag = params.string_type
        }
    }
    if universal_tag == TAG_UTC_TIME {
        if t.class == CLASS_UNIVERSAL {
            if t.tag == TAG_GENERALIZED_TIME {
                universal_tag = t.tag
            }
        } else if params.time_type != 0 {
            universal_tag = params.time_type
        }
    }
    if params.set {
        universal_tag = TAG_SET
    }
    let mutable match_any_class_and_tag = match_any
    let mutable expected_class = CLASS_UNIVERSAL
    let mutable expected_tag = universal_tag
    if not params.explicit and params.tag != nil {
        expected_class = CLASS_CONTEXT_SPECIFIC
        expected_tag = *params.tag
        match_any_class_and_tag = false
    }
    if not params.explicit and params.application and params.tag != nil {
        expected_class = CLASS_APPLICATION
        expected_tag = *params.tag
        match_any_class_and_tag = false
    }
    if not params.explicit and params.private and params.tag != nil {
        expected_class = CLASS_PRIVATE
        expected_tag = *params.tag
        match_any_class_and_tag = false
    }
    if (not match_any_class_and_tag and (t.class != expected_class or t.tag != expected_tag)) or (not match_any and t.is_compound != compound_type) {
        let ok = set_default_value(v, params)
        if ok {
            offset = init_offset
        } else {
            err = StructuralError { msg: fmt::sprintf("tags don't match (%d vs %+v) %+v %s @%d", expected_tag, t, params, field_type.name(), offset) }
        }
        return (offset, err)
    }
    if invalid_length(offset, t.length, bytes.length()) {
        err = SyntaxError { msg: "data truncated" }
        return (offset, err)
    }
    let inner_bytes = bytes[offset..<offset + t.length]
    offset += t.length
    when v.addr().interface() is {
        &RawValue as v => {
            *v = RawValue {
                class: t.class,
                tag: t.tag,
                is_compound: t.is_compound,
                bytes: inner_bytes,
                full_bytes: bytes[init_offset..<offset],
            }
            return (offset, err)
        }
        &ObjectIdentifier as v => {
            (*v, err) = parse_object_identifier(inner_bytes)
            return (offset, err)
        }
        &BitString as v => {
            (*v, err) = parse_bit_string(inner_bytes)
            return (offset, err)
        }
        &time::Time as v => {
            if universal_tag == TAG_UTC_TIME {
                (*v, err) = parse_utc_time(inner_bytes)
                return (offset, err)
            }
            (*v, err) = parse_generalized_time(inner_bytes)
            return (offset, err)
        }
        &Enumerated as v => {
            let (parsed_int, err1) = parse_int32(inner_bytes)
            if err1 == nil {
                *v = parsed_int as Enumerated
            }
            err = err1
            return (offset, err)
        }
        &Flag as v => {
            *v = true
            return (offset, err)
        }
        &&big::Int as v => {
            let (parsed_int, err1) = parse_big_int(inner_bytes)
            if err1 == nil {
                *v = parsed_int
            }
            err = err1
            return (offset, err)
        }
    }
    {
        let val = v
        when val.kind() is {
            reflect::BOOL => {
                let (parsed_bool, err1) = parse_bool(inner_bytes)
                if err1 == nil {
                    val.set_bool(parsed_bool)
                }
                err = err1
                return (offset, err)
            }
            reflect::INT | reflect::INT32 | reflect::INT64 => {
                if val.type().size() == 4 {
                    let (parsed_int, err1) = parse_int32(inner_bytes)
                    if err1 == nil {
                        val.set_int(parsed_int as int64)
                    }
                    err = err1
                } else {
                    let (parsed_int, err1) = parse_int64(inner_bytes)
                    if err1 == nil {
                        val.set_int(parsed_int)
                    }
                    err = err1
                }
                return (offset, err)
            }
            reflect::STRUCT => {
                let struct_type = field_type
                {
                    let mutable i = 0
                    while i < struct_type.num_field() {
                        if not struct_type.field(i).is_exported() {
                            err = StructuralError { msg: "struct contains unexported fields" }
                            return (offset, err)
                        }
                        i += 1
                    }
                }
                if struct_type.num_field() > 0 and struct_type.field(0).type == raw_contents_type {
                    let bytes = bytes[init_offset..<offset]
                    val.field(0).set(reflect::value_of(bytes as RawContent))
                }
                let mutable inner_offset = 0
                {
                    let mutable i = 0
                    while i < struct_type.num_field() {
                        let field = struct_type.field(i)
                        if i == 0 and field.type == raw_contents_type {
                            i += 1
                            continue
                        }
                        (inner_offset, err) = parse_field(val.field(i), inner_bytes, inner_offset, parse_field_parameters(field.tag.get("asn1")), depth)
                        if err != nil {
                            return (offset, err)
                        }
                        i += 1
                    }
                }
                return (offset, err)
            }
            reflect::SLICE => {
                let slice_type = field_type
                if slice_type.elem().kind() == reflect::UINT8 {
                    val.set(reflect::make_slice(slice_type, inner_bytes.length(), inner_bytes.length()))
                    reflect::copy(val, reflect::value_of(inner_bytes))
                    return (offset, err)
                }
                let (new_slice, err1) = parse_sequence_of(inner_bytes, slice_type, slice_type.elem(), depth)
                if err1 == nil {
                    val.set(new_slice)
                }
                err = err1
                return (offset, err)
            }
            reflect::STRING => {
                let mutable v: string = ""
                when universal_tag is {
                    TAG_PRINTABLE_STRING => {
                        (v, err) = parse_printable_string(inner_bytes)
                    }
                    TAG_NUMERIC_STRING => {
                        (v, err) = parse_numeric_string(inner_bytes)
                    }
                    TAG_IA5_STRING => {
                        (v, err) = parse_ia5_string(inner_bytes)
                    }
                    TAG_T61_STRING => {
                        (v, err) = parse_t61_string(inner_bytes)
                    }
                    TAG_UTF8_STRING => {
                        (v, err) = parse_utf8_string(inner_bytes)
                    }
                    TAG_GENERAL_STRING => {
                        (v, err) = parse_t61_string(inner_bytes)
                    }
                    TAG_BMP_STRING => {
                        (v, err) = parse_bmp_string(inner_bytes)
                    }
                    _ => {
                        err = SyntaxError { msg: fmt::sprintf("internal error: unknown string type %d", universal_tag) }
                    }
                }
                if err == nil {
                    val.set_string(v)
                }
                return (offset, err)
            }
        }
    }
    err = StructuralError { msg: "unsupported: " + v.type().string() }
    return (offset, err)
}

// can_have_default_value reports whether k is a Kind that we will set a default
// value for. (A signed integer, essentially.)
function can_have_default_value(k: reflect::Kind) -> boolean {
    when k is {
        reflect::INT | reflect::INT8 | reflect::INT16 | reflect::INT32 | reflect::INT64 => {
            return true
        }
    }
    return false
}

// set_default_value is used to install a default value, from a tag string, into
// a Value. It is successful if the field was optional, even if a default value
// wasn't provided or it failed to install it into the Value.
function set_default_value(v: reflect::Value, params: FieldParameters) -> boolean {
    let mutable ok: boolean = false
    if not params.optional {
        return ok
    }
    ok = true
    if params.default_value == nil {
        return ok
    }
    if can_have_default_value(v.kind()) {
        v.set_int(*params.default_value)
    }
    return ok
}

// unmarshal parses the DER-encoded ASN.1 data structure b
// and uses the reflect package to fill in an arbitrary value pointed at by val.
// Because Unmarshal uses the reflect package, the structs
// being written to must use upper case field names. If val
// is nil or not a pointer, Unmarshal returns an error.
// After parsing b, any bytes that were leftover and not used to fill
// val will be returned in rest. When parsing a SEQUENCE into a struct,
// any trailing elements of the SEQUENCE that do not have matching
// fields in val will not be included in rest, as these are considered
// valid elements of the SEQUENCE and not trailing data.
// - An ASN.1 INTEGER can be written to an int, int32, int64,
// or *`big::Int`.
// If the encoded value does not fit in the Go type,
// Unmarshal returns a parse error.
// - An ASN.1 BIT STRING can be written to a `BitString`.
// - An ASN.1 OCTET STRING can be written to a [byte].
// - An ASN.1 OBJECT IDENTIFIER can be written to an `ObjectIdentifier`.
// - An ASN.1 ENUMERATED can be written to an `Enumerated`.
// - An ASN.1 UTCTIME or GENERALIZEDTIME can be written to a `time::Time`.
// - An ASN.1 PrintableString, IA5String, or NumericString can be written to a string.
// - Any of the above ASN.1 values can be written to an interface{}.
// The value stored in the interface has the corresponding Go type.
// For integers, that type is int64.
// - An ASN.1 SEQUENCE OF x or SET OF x can be written
// to a slice if an x can be written to the slice's element type.
// - An ASN.1 SEQUENCE or SET can be written to a struct
// if each of the elements in the sequence can be
// written to the corresponding element in the struct.
// The following tags on struct fields have special meaning to Unmarshal:
// application specifies that an APPLICATION tag is used
// private     specifies that a PRIVATE tag is used
// default:x   sets the default value for optional integer fields (only used if optional is also present)
// explicit    specifies that an additional, explicit tag wraps the implicit one
// optional    marks the field as ASN.1 OPTIONAL
// set         causes a SET, rather than a SEQUENCE type to be expected
// tag:x       specifies the ASN.1 tag number; implies ASN.1 CONTEXT SPECIFIC
// When decoding an ASN.1 value with an IMPLICIT tag into a string field,
// Unmarshal will default to a PrintableString, which doesn't support
// characters such as '@' and '&'. To force other encodings, use the following
// tags:
// ia5     causes strings to be unmarshaled as ASN.1 IA5String values
// numeric causes strings to be unmarshaled as ASN.1 NumericString values
// utf8    causes strings to be unmarshaled as ASN.1 UTF8String values
// When decoding an ASN.1 value with an IMPLICIT tag into a time.Time field,
// Unmarshal will default to a UTCTime, which doesn't support time zones or
// fractional seconds. To force usage of GeneralizedTime, use the following
// tag:
// generalized causes time.Times to be unmarshaled as ASN.1 GeneralizedTime values
// If the type of the first field of a structure is RawContent then the raw
// ASN1 contents of the struct will be stored in it.
// If the name of a slice type ends with "SET" then it's treated as if
// the "set" tag was set on it. This results in interpreting the type as a
// SET OF x rather than a SEQUENCE OF x. This can be used with nested slices
// where a struct tag cannot be given.
// Other ASN.1 types are not supported; if it encounters them,
// Unmarshal returns a parse error.
export function unmarshal(b: [byte], val: any) -> ([byte], Error) {
    return unmarshal_with_params(b, val, "")
}

// An invalidUnmarshalError describes an invalid argument passed to Unmarshal.
// (The argument to Unmarshal must be a non-nil pointer.)
struct InvalidUnmarshalError {
    export type: reflect::Type,
}

export function (e: &InvalidUnmarshalError).error() -> string {
    if e.type == nil {
        return "asn1: Unmarshal recipient value is nil"
    }
    if e.type.kind() != reflect::POINTER {
        return "asn1: Unmarshal recipient value is non-pointer " + e.type.string()
    }
    return "asn1: Unmarshal recipient value is nil " + e.type.string()
}

// unmarshal_with_params allows field parameters to be specified for the
// top-level element. The form of the params is the same as the field tags.
export function unmarshal_with_params(b: [byte], val: any, params: string) -> ([byte], Error) {
    let mutable err: Error = nil
    let v = reflect::value_of(val)
    if v.kind() != reflect::POINTER or v.is_nil() {
        return (nil, &InvalidUnmarshalError { type: reflect::type_of(val) })
    }
    let mutable offset: integer = 0
    (offset, err) = parse_field(v.elem(), b, 0, parse_field_parameters(params), 0)
    if err != nil {
        return (nil, err)
    }
    return (b[offset..], nil)
}

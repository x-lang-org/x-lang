// ASN.1 DER encoder/decoder helpers (encoding/asn1): TLV parsing, universal
// tag constants, OID formatting, bit string alignment and DER marshaling of
// integers, octet strings, booleans, sequences and object identifiers.

module asn1

import bytes
import errors
import strings

constant ASN1_CLASS_UNIVERSAL = 0
constant ASN1_CLASS_APPLICATION = 1
constant ASN1_CLASS_CONTEXT_SPECIFIC = 2
constant ASN1_CLASS_PRIVATE = 3

constant ASN1_TAG_BOOLEAN = 1
constant ASN1_TAG_INTEGER = 2
constant ASN1_TAG_BIT_STRING = 3
constant ASN1_TAG_OCTET_STRING = 4
constant ASN1_TAG_NULL = 5
constant ASN1_TAG_OID = 6
constant ASN1_TAG_ENUM = 10
constant ASN1_TAG_UTF8_STRING = 12
constant ASN1_TAG_SEQUENCE = 16
constant ASN1_TAG_SET = 17
constant ASN1_TAG_NUMERIC_STRING = 18
constant ASN1_TAG_PRINTABLE_STRING = 19
constant ASN1_TAG_T61_STRING = 20
constant ASN1_TAG_IA5_STRING = 22
constant ASN1_TAG_UTC_TIME = 23
constant ASN1_TAG_GENERALIZED_TIME = 24
constant ASN1_TAG_GENERAL_STRING = 27
constant ASN1_TAG_BMP_STRING = 30

constant ASN1_NULL_BYTES = "\x05\x00"

record Asn1RawValue {
    class_value: integer,
    tag: integer,
    is_compound: boolean,
    bytes: Bytes,
    full_bytes: Bytes,
}

record Asn1BitString {
    bytes: Bytes,
    bit_length: integer,
}

record Asn1ObjectIdentifier {
    ids: [integer],
}

record Asn1StructuralError {
    msg: string,
}

record Asn1SyntaxError {
    msg: string,
}

record Asn1Pair {
    first: integer,
    second: integer,
}

record Asn1Decoded {
    value: Asn1RawValue,
    next: integer,
}

function asn1_structural_error_message(e: Asn1StructuralError) -> string {
    return e.msg
}

function asn1_syntax_error_message(e: Asn1SyntaxError) -> string {
    return e.msg
}

function asn1_u8(data: Bytes, offset: integer) -> integer {
    if offset < 0 or offset >= bytes.length(data) then { return 0 }
    return _runtime_bytes_get(data, offset) & 255
}

function asn1_null_bytes() -> Bytes {
    let out = bytes.new()
    bytes.append(out, 5)
    bytes.append(out, 0)
    return out
}

function asn1_null_raw_value() -> Asn1RawValue {
    return Asn1RawValue(class_value: 0, tag: 5, is_compound: false, bytes: bytes.new(), full_bytes: asn1_null_bytes())
}

function asn1_parse_tlv(data: Bytes, offset: integer) -> Result<Asn1Decoded, Error> {
    let total = bytes.length(data)
    if offset < 0 or offset + 2 > total then {
        return Result.error(problem: errors.new(kind: ErrorKind.invalid_data, message: "asn1: truncated tag or length"))
    }
    let mutable pos = offset
    let first = asn1_u8(data, pos)
    pos += 1
    let class_value = first >> 6
    let is_compound = (first & 32) != 0
    let mutable tag = first & 31
    if tag == 31 then {
        let tag_result = asn1_parse_base128(data, pos)
        when tag_result is {
            Result.ok(value: pair) => {
                tag = pair.first
                pos = pair.second
            }
            Result.error(problem: e) => { return Result.error(problem: e) }
        }
    }
    let len_result = asn1_parse_length(data, pos)
    let mutable length = 0
    when len_result is {
        Result.ok(value: pair) => {
            length = pair.first
            pos = pair.second
        }
        Result.error(problem: e) => { return Result.error(problem: e) }
    }
    if length < 0 or pos + length > total then {
        return Result.error(problem: errors.new(kind: ErrorKind.invalid_data, message: "asn1: data truncated"))
    }
    let content = bytes.slice(data, pos, pos + length)
    let full = bytes.slice(data, offset, pos + length)
    let raw = Asn1RawValue(class_value: class_value, tag: tag, is_compound: is_compound, bytes: content, full_bytes: full)
    return Result.ok(value: Asn1Decoded(value: raw, next: pos + length))
}

function asn1_parse_base128(data: Bytes, offset: integer) -> Result<Asn1Pair, Error> {
    let total = bytes.length(data)
    let mutable pos = offset
    let mutable value = 0
    let mutable count = 0
    let mutable running = true
    while running {
        if pos >= total or count > 4 then {
            return Result.error(problem: errors.new(kind: ErrorKind.invalid_data, message: "asn1: base-128 tag overflow"))
        }
        let b = asn1_u8(data, pos)
        pos += 1
        value = (value << 7) | (b & 127)
        count += 1
        if (b & 128) == 0 then { running = false }
    }
    return Result.ok(value: Asn1Pair(first: value, second: pos))
}

function asn1_parse_length(data: Bytes, offset: integer) -> Result<Asn1Pair, Error> {
    let total = bytes.length(data)
    if offset >= total then {
        return Result.error(problem: errors.new(kind: ErrorKind.invalid_data, message: "asn1: truncated length"))
    }
    let first = asn1_u8(data, offset)
    let mutable pos = offset + 1
    if first < 128 then { return Result.ok(value: Asn1Pair(first: first, second: pos)) }
    let count = first & 127
    if count == 0 or count > 4 or pos + count > total then {
        return Result.error(problem: errors.new(kind: ErrorKind.invalid_data, message: "asn1: invalid length"))
    }
    let mutable length = 0
    let mutable i = 0
    while i < count {
        length = (length << 8) | asn1_u8(data, pos)
        pos += 1
        i += 1
    }
    return Result.ok(value: Asn1Pair(first: length, second: pos))
}

function asn1_parse_integer(raw: Asn1RawValue) -> Result<integer, Error> {
    let content = raw.bytes
    let n = bytes.length(content)
    if n == 0 then { return Result.error(problem: errors.new(kind: ErrorKind.invalid_data, message: "asn1: empty integer")) }
    // DER INTEGER is a two's-complement big-endian value.  Strip redundant
    // leading sign bytes (0x00 for non-negative values, 0xFF for negative) and
    // reject values that do not fit in 64 bits.
    let first_byte = asn1_u8(content, 0)
    let negative = (first_byte & 128) != 0
    let mutable sign_byte = 0
    if negative then { sign_byte = 255 }
    let mutable start = 0
    while start + 1 < n and asn1_u8(content, start) == sign_byte and ((asn1_u8(content, start + 1) & 128) != 0) == negative {
        start += 1
    }
    let significant = n - start
    if significant > 8 then {
        return Result.error(problem: errors.new(kind: ErrorKind.invalid_data, message: "asn1: integer too large"))
    }
    let mutable value = 0
    let mutable i = start
    while i < n {
        value = (value << 8) | asn1_u8(content, i)
        i += 1
    }
    if negative and significant == 8 then {
        // The 8-byte value already has the sign bit set and is the correct
        // signed two's-complement result (e.g. -1 is 0xff..ff).
        return Result.ok(value: value)
    }
    if negative then {
        value = value - (1 << (8 * significant))
    }
    return Result.ok(value: value)
}

function asn1_parse_oid(raw: Asn1RawValue) -> Result<Asn1ObjectIdentifier, Error> {
    let content = raw.bytes
    let n = bytes.length(content)
    if n == 0 then {
        return Result.error(problem: errors.new(kind: ErrorKind.invalid_data, message: "asn1: empty OID"))
    }
    let mutable ids: [integer] = []
    let first = asn1_u8(content, 0)
    if first < 40 then {
        ids.push(0)
        ids.push(first)
    } else if first < 80 then {
        ids.push(1)
        ids.push(first - 40)
    } else {
        ids.push(2)
        ids.push(first - 80)
    }
    let mutable pos = 1
    while pos < n {
        let mutable value = 0
        let mutable more = true
        while more {
            if pos >= n then {
                return Result.error(problem: errors.new(kind: ErrorKind.invalid_data, message: "asn1: truncated OID"))
            }
            let b = asn1_u8(content, pos)
            pos += 1
            value = (value << 7) | (b & 127)
            if (b & 128) == 0 then { more = false }
        }
        ids.push(value)
    }
    return Result.ok(value: Asn1ObjectIdentifier(ids: ids))
}

function asn1_oid_string(oid: Asn1ObjectIdentifier) -> string {
    let mutable text = new_string_builder()
    let mutable i = 0
    while i < oid.ids.length() {
        if i > 0 then { text.append_char('.') }
        text.append_string(string(oid.ids[i]))
        i += 1
    }
    return text.to_string()
}

function asn1_oid_equal(a: Asn1ObjectIdentifier, b: Asn1ObjectIdentifier) -> boolean {
    if a.ids.length() != b.ids.length() then { return false }
    let mutable i = 0
    while i < a.ids.length() {
        if a.ids[i] != b.ids[i] then { return false }
        i += 1
    }
    return true
}

function asn1_bit_string_at(bs: Asn1BitString, i: integer) -> integer {
    if i < 0 or i >= bs.bit_length then { return 0 }
    let byte_index = i / 8
    if byte_index < 0 or byte_index >= bytes.length(bs.bytes) then { return 0 }
    let byte_value = asn1_u8(bs.bytes, byte_index)
    return (byte_value >> (7 - (i % 8))) & 1
}

function asn1_bit_string_right_align(bs: Asn1BitString) -> Asn1BitString {
    let shift = 8 - (bs.bit_length % 8)
    let n = bytes.length(bs.bytes)
    if shift == 8 or n == 0 then {
        return Asn1BitString(bytes: bytes.copy(bs.bytes), bit_length: bs.bit_length)
    }
    let out_bytes = bytes.new()
    let mutable first_byte = asn1_u8(bs.bytes, 0) >> shift
    bytes.append(out_bytes, first_byte)
    let mutable i = 1
    while i < n {
        let mutable value = (asn1_u8(bs.bytes, i - 1) << (8 - shift)) & 255
        value = value | (asn1_u8(bs.bytes, i) >> shift)
        bytes.append(out_bytes, value)
        i += 1
    }
    return Asn1BitString(bytes: out_bytes, bit_length: bs.bit_length)
}

function asn1_append_length(out: Bytes, length: integer) {
    if length < 128 then {
        bytes.append(out, length & 127)
    } else if length < 256 then {
        bytes.append(out, 129)
        bytes.append(out, length)
    } else {
        bytes.append(out, 130)
        bytes.append(out, (length >> 8) & 255)
        bytes.append(out, length & 255)
    }
}

function asn1_marshal_tlv(tag: integer, content: Bytes) -> Bytes {
    let out = bytes.new()
    bytes.append(out, tag & 255)
    asn1_append_length(out, bytes.length(content))
    bytes.append_bytes(out, content)
    return out
}

function asn1_marshal_integer(value: integer) -> Bytes {
    let content = bytes.new()
    let negative = value < 0
    let mutable v = value
    if v == 0 then {
        bytes.append(content, 0)
    } else if negative then {
        // Minimal two's-complement big-endian encoding of a negative value.
        let mutable stack: [integer] = []
        while v != -1 {
            stack.push(v & 255)
            v = v >> 8
        }
        // If the top byte's sign bit is not set, prepend 0xFF.
        if stack.length() == 0 or (stack[stack.length() - 1] & 128) == 0 then {
            stack.push(255)
        }
        let mutable idx = stack.length() - 1
        while idx >= 0 {
            bytes.append(content, stack[idx])
            idx -= 1
        }
    } else {
        let mutable stack: [integer] = []
        while v > 0 {
            stack.push(v & 255)
            v = v >> 8
        }
        let mutable idx = stack.length() - 1
        while idx >= 0 {
            bytes.append(content, stack[idx])
            idx -= 1
        }
        if asn1_u8(content, 0) >= 128 then {
            let prefixed = bytes.new()
            bytes.append(prefixed, 0)
            bytes.append_bytes(prefixed, content)
            return asn1_marshal_tlv(2, prefixed)
        }
    }
    return asn1_marshal_tlv(2, content)
}

function asn1_marshal_octet_string(data: Bytes) -> Bytes {
    return asn1_marshal_tlv(4, data)
}

function asn1_marshal_boolean(flag: boolean) -> Bytes {
    let content = bytes.new()
    if flag then { bytes.append(content, 255) } else { bytes.append(content, 0) }
    return asn1_marshal_tlv(1, content)
}

function asn1_marshal_oid(ids: [integer]) -> Result<Bytes, Error> {
    if ids.length() < 2 then {
        return Result.error(problem: errors.new(kind: ErrorKind.invalid_input, message: "asn1: OID must have at least two components"))
    }
    let content = bytes.new()
    bytes.append(content, ids[0] * 40 + ids[1])
    let mutable i = 2
    while i < ids.length() {
        let mutable value = ids[i]
        let mutable stack: [integer] = []
        if value == 0 then { stack.push(0) } else {
            while value > 0 {
                stack.push(value & 127)
                value = value >> 7
            }
        }
        let mutable idx = stack.length() - 1
        while idx >= 0 {
            let mutable byte_value = stack[idx]
            if idx > 0 then { byte_value = byte_value | 128 }
            bytes.append(content, byte_value)
            idx -= 1
        }
        i += 1
    }
    return Result.ok(value: asn1_marshal_tlv(6, content))
}

function asn1_marshal_sequence(content: Bytes) -> Bytes {
    return asn1_marshal_tlv(0x30, content)
}

function asn1_marshal_with_params_integer(value: integer, params: string) -> Bytes {
    if params == "tag:0,explicit" then {
        return asn1_marshal_tlv(0xa0, asn1_marshal_integer(value))
    }
    return asn1_marshal_integer(value)
}

function asn1_marshal_integer_default(value: integer) -> Bytes {
    return asn1_marshal_integer(value)
}

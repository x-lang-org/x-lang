// Copyright 2023 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// Translated from go1.27.5 src/crypto/x509/oid.go
module x509

import bytes
import encoding.asn1
import errors
import math
import math.big
import math.bits
import strconv
import strings

let err_invalid_oid = errors::new("invalid oid")

// An OID represents an ASN.1 OBJECT IDENTIFIER.
export struct OID {
    der: [byte],
}

// parse_oid parses a Object Identifier string, represented by ASCII numbers separated by dots.
export function parse_oid(oid: string) -> (OID, Error) {
    let mutable o = OID {}
    return (o, o.unmarshal_oid_text(oid))
}

function new_oid_from_der(der: [byte]) -> (OID, boolean) {
    if der.length() == 0 or der[der.length() - 1] & 0x80 != 0 {
        return (OID {}, false)
    }
    let mutable start = 0
    for (i, v) in der {
        if i == start and v == 0x80 {
            return (OID {}, false)
        }
        if v & 0x80 == 0 {
            start = i + 1
        }
    }
    return (OID { der: der }, true)
}

// oid_from_ints creates a new OID using ints, each integer is a separate component.
export function oid_from_ints(oid: [uint64]) -> (OID, Error) {
    if oid.length() < 2 or oid[0] > 2 or (oid[0] < 2 and oid[1] >= 40) {
        return (OID {}, err_invalid_oid)
    }
    let mutable length = base128_int_length(oid[0] * 40 + oid[1])
    for v in oid[2..] {
        length += base128_int_length(v)
    }
    let mutable der = ([byte])::with_capacity(length)
    der = append_base128_int(der, oid[0] * 40 + oid[1])
    for v in oid[2..] {
        der = append_base128_int(der, v)
    }
    return (OID { der: der }, nil)
}

function base128_int_length(n: uint64) -> integer {
    if n == 0 {
        return 1
    }
    return (bits::len64(n) + 6) / 7
}

function append_base128_int(mutable dst: [byte], n: uint64) -> [byte] {
    {
        let mutable i = base128_int_length(n) - 1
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

function base128_big_int_length(mutable n: &big::Int) -> integer {
    if n.cmp(big::new_int(0)) == 0 {
        return 1
    }
    return (n.bit_len() + 6) / 7
}

function append_base128_big_int(mutable dst: [byte], mutable n: &big::Int) -> [byte] {
    if n.cmp(big::new_int(0)) == 0 {
        return dst.appending(0)
    }
    {
        let mutable i = base128_big_int_length(n) - 1
        while i >= 0 {
            let mutable o = big::new_int(0).rsh(n, (i as uint) * 7).bits()[0] as byte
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

// OID.append_text implements [encoding.TextAppender]
export function (o: OID).append_text(b: [byte]) -> ([byte], Error) {
    return (b.extend(o.string()), nil)
}

// OID.marshal_text implements [encoding.TextMarshaler]
export function (o: OID).marshal_text() -> ([byte], Error) {
    return o.append_text(nil)
}

// OID.unmarshal_text implements [encoding.TextUnmarshaler]
export function (mutable o: &OID).unmarshal_text(text: [byte]) -> Error {
    return o.unmarshal_oid_text(text as string)
}

function (mutable o: &OID).unmarshal_oid_text(mutable oid: string) -> Error {
    for c in oid {
        let is_digit = c >= '0' and c <= '9'
        if not is_digit and c != '.' {
            return err_invalid_oid
        }
    }
    let mutable first_num: string = ""
    let mutable second_num: string = ""
    let mutable next_component_exists: boolean = false
    (first_num, oid, next_component_exists) = strings::cut(oid, ".")
    if not next_component_exists {
        return err_invalid_oid
    }
    (second_num, oid, next_component_exists) = strings::cut(oid, ".")
    let mutable first = big::new_int(0)
    let mutable second = big::new_int(0)
    {
        let (_, ok) = first.set_string(first_num, 10)
        if not ok {
            return err_invalid_oid
        }
    }
    {
        let (_, ok) = second.set_string(second_num, 10)
        if not ok {
            return err_invalid_oid
        }
    }
    if first.cmp(big::new_int(2)) > 0 or (first.cmp(big::new_int(2)) < 0 and second.cmp(big::new_int(40)) >= 0) {
        return err_invalid_oid
    }
    let mutable first_component = first.mul(first, big::new_int(40))
    first_component.add(first_component, second)
    let mutable der = append_base128_big_int(([byte])::with_capacity(32), first_component)
    while next_component_exists {
        let mutable str_num: string = ""
        (str_num, oid, next_component_exists) = strings::cut(oid, ".")
        let (b, ok) = big::new_int(0).set_string(str_num, 10)
        if not ok {
            return err_invalid_oid
        }
        der = append_base128_big_int(der, b)
    }
    o.der = der
    return nil
}

// OID.append_binary implements [encoding.BinaryAppender]
export function (o: OID).append_binary(b: [byte]) -> ([byte], Error) {
    return (b.extend(o.der), nil)
}

// OID.marshal_binary implements [encoding.BinaryMarshaler]
export function (o: OID).marshal_binary() -> ([byte], Error) {
    return o.append_binary(nil)
}

// OID.unmarshal_binary implements [encoding.BinaryUnmarshaler]
export function (mutable o: &OID).unmarshal_binary(b: [byte]) -> Error {
    let (oid, ok) = new_oid_from_der(bytes::clone(b))
    if not ok {
        return err_invalid_oid
    }
    *o = oid
    return nil
}

// OID.equal returns true when oid and other represents the same Object Identifier.
export function (oid: OID).equal(other: OID) -> boolean {
    return bytes::equal(oid.der, other.der)
}

function parse_base128_int(bytes: [byte], init_offset: integer) -> (integer, integer, boolean) {
    let mutable ret: integer = 0
    let mutable offset: integer = 0
    let mutable failed: boolean = false
    offset = init_offset
    let mutable ret64: int64 = 0
    {
        let mutable shifted = 0
        while offset < bytes.length() {
            if shifted == 5 {
                failed = true
                return (ret, offset, failed)
            }
            ret64 <<= 7
            let b = bytes[offset]
            if shifted == 0 and b == 0x80 {
                failed = true
                return (ret, offset, failed)
            }
            ret64 |= (b & 0x7f) as int64
            offset += 1
            if b & 0x80 == 0 {
                ret = ret64 as integer
                if ret64 > math::MAX_INT32 {
                    failed = true
                }
                return (ret, offset, failed)
            }
            shifted += 1
        }
    }
    failed = true
    return (ret, offset, failed)
}

// OID.equal_asn1_oid returns whether an OID equals an asn1.ObjectIdentifier. If
// asn1.ObjectIdentifier cannot represent the OID specified by oid, because
// a component of OID requires more than 31 bits, it returns false.
export function (oid: OID).equal_asn1_oid(other: asn1::ObjectIdentifier) -> boolean {
    if other.length() < 2 {
        return false
    }
    let (mutable v, mutable offset, mutable failed) = parse_base128_int(oid.der, 0)
    if failed {
        return false
    }
    if v < 80 {
        let a = v / 40
        let b = v % 40
        if other[0] != a or other[1] != b {
            return false
        }
    } else {
        let a = 2
        let b = v - 80
        if other[0] != a or other[1] != b {
            return false
        }
    }
    let mutable i = 2
    while offset < oid.der.length() {
        (v, offset, failed) = parse_base128_int(oid.der, offset)
        if failed {
            return false
        }
        if i >= other.length() or v != other[i] {
            return false
        }
        i += 1
    }
    return i == other.length()
}

// OID.string returns the string representation of the Object Identifier.
export function (oid: OID).string() -> string {
    let mutable b = strings::Builder {}
    b.grow(32)
    const VAL_SIZE = 64
    const BITS_PER_BYTE = 7
    const MAX_VAL_SAFE_SHIFT = (1 << (VAL_SIZE - BITS_PER_BYTE)) - 1
    let mutable start = 0
    let mutable val = 0 as uint64
    let mutable num_buf = ([byte])::with_capacity(21)
    let mutable big_val: &big::Int = nil
    let mutable overflow: boolean = false
    for (i, v) in oid.der {
        let cur_val = v & 0x7F
        let val_end = v & 0x80 == 0
        if val_end {
            if start != 0 {
                b.write_byte('.')
            }
        }
        if not overflow and val > MAX_VAL_SAFE_SHIFT {
            if big_val == nil {
                big_val = &big::Int {}
            }
            big_val = big_val.set_uint64(val)
            overflow = true
        }
        if overflow {
            big_val = big_val.lsh(big_val, BITS_PER_BYTE).or(big_val, big::new_int(cur_val as int64))
            if val_end {
                if start == 0 {
                    b.write_string("2.")
                    big_val = big_val.sub(big_val, big::new_int(80))
                }
                num_buf = big_val.append(num_buf, 10)
                b.write(num_buf)
                num_buf = num_buf[..<0]
                val = 0
                start = i + 1
                overflow = false
            }
            continue
        }
        val <<= BITS_PER_BYTE
        val |= cur_val as uint64
        if val_end {
            if start == 0 {
                if val < 80 {
                    b.write(strconv::append_uint(num_buf, val / 40, 10))
                    b.write_byte('.')
                    b.write(strconv::append_uint(num_buf, val % 40, 10))
                } else {
                    b.write_string("2.")
                    b.write(strconv::append_uint(num_buf, val - 80, 10))
                }
            } else {
                b.write(strconv::append_uint(num_buf, val, 10))
            }
            val = 0
            start = i + 1
        }
    }
    return b.string()
}

function (oid: OID).to_asn1_oid() -> (asn1::ObjectIdentifier, boolean) {
    let mutable out = ([integer])::with_capacity(oid.der.length() + 1)
    const VAL_SIZE = 31
    const BITS_PER_BYTE = 7
    const MAX_VAL_SAFE_SHIFT = (1 << (VAL_SIZE - BITS_PER_BYTE)) - 1
    let mutable val = 0
    for v in oid.der {
        if val > MAX_VAL_SAFE_SHIFT {
            return (nil, false)
        }
        val <<= BITS_PER_BYTE
        val |= (v & 0x7F) as integer
        if v & 0x80 == 0 {
            if out.length() == 0 {
                if val < 80 {
                    out = out.appending(val / 40)
                    out = out.appending(val % 40)
                } else {
                    out = out.appending(2)
                    out = out.appending(val - 80)
                }
                val = 0
                continue
            }
            out = out.appending(val)
            val = 0
        }
    }
    return (out, true)
}

// oid_from_asn1_oid creates a new OID using asn1OID.
export function oid_from_asn1_oid(asn1_oid: asn1::ObjectIdentifier) -> (OID, Error) {
    let mutable uint64_oid = ([uint64])::with_capacity(asn1_oid.length())
    for component in asn1_oid {
        if component < 0 {
            return (OID {}, errors::new("x509: OID components must be non-negative"))
        }
        uint64_oid = uint64_oid.appending(component as uint64)
    }
    return oid_from_ints(uint64_oid)
}

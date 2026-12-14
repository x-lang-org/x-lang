// Copyright 2023 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// Translated from go1.27.5 src/crypto/x509/oid_test.go
module x509

import encoding
import encoding.asn1
import math
import testing

let oid_tests: [struct { raw: [byte], valid: boolean, str: string, ints: [uint64] }] = [struct { raw: [byte], valid: boolean, str: string, ints: [uint64] } { raw: [], valid: false, str: "", ints: nil }, struct { raw: [byte], valid: boolean, str: string, ints: [uint64] } {
    raw: [0x80, 0x01],
    valid: false,
    str: "",
    ints: nil,
}, struct { raw: [byte], valid: boolean, str: string, ints: [uint64] } {
    raw: [0x01, 0x80, 0x01],
    valid: false,
    str: "",
    ints: nil,
}, struct { raw: [byte], valid: boolean, str: string, ints: [uint64] } {
    raw: [1, 2, 3],
    valid: true,
    str: "0.1.2.3",
    ints: [0, 1, 2, 3],
}, struct { raw: [byte], valid: boolean, str: string, ints: [uint64] } {
    raw: [41, 2, 3],
    valid: true,
    str: "1.1.2.3",
    ints: [1, 1, 2, 3],
}, struct { raw: [byte], valid: boolean, str: string, ints: [uint64] } {
    raw: [86, 2, 3],
    valid: true,
    str: "2.6.2.3",
    ints: [2, 6, 2, 3],
}, struct { raw: [byte], valid: boolean, str: string, ints: [uint64] } {
    raw: [41, 255, 255, 255, 127],
    valid: true,
    str: "1.1.268435455",
    ints: [1, 1, 268435455],
}, struct { raw: [byte], valid: boolean, str: string, ints: [uint64] } {
    raw: [41, 0x87, 255, 255, 255, 127],
    valid: true,
    str: "1.1.2147483647",
    ints: [1, 1, 2147483647],
}, struct { raw: [byte], valid: boolean, str: string, ints: [uint64] } {
    raw: [41, 255, 255, 255, 255, 127],
    valid: true,
    str: "1.1.34359738367",
    ints: [1, 1, 34359738367],
}, struct { raw: [byte], valid: boolean, str: string, ints: [uint64] } {
    raw: [42, 255, 255, 255, 255, 255, 255, 255, 255, 127],
    valid: true,
    str: "1.2.9223372036854775807",
    ints: [1, 2, 9223372036854775807],
}, struct { raw: [byte], valid: boolean, str: string, ints: [uint64] } {
    raw: [43, 0x81, 255, 255, 255, 255, 255, 255, 255, 255, 127],
    valid: true,
    str: "1.3.18446744073709551615",
    ints: [1, 3, 18446744073709551615],
}, struct { raw: [byte], valid: boolean, str: string, ints: [uint64] } {
    raw: [44, 0x83, 255, 255, 255, 255, 255, 255, 255, 255, 127],
    valid: true,
    str: "1.4.36893488147419103231",
    ints: nil,
}, struct { raw: [byte], valid: boolean, str: string, ints: [uint64] } {
    raw: [85, 255, 255, 255, 255, 255, 255, 255, 255, 255, 127],
    valid: true,
    str: "2.5.1180591620717411303423",
    ints: nil,
}, struct { raw: [byte], valid: boolean, str: string, ints: [uint64] } {
    raw: [85, 255, 255, 255, 255, 255, 255, 255, 255, 255, 255, 255, 127],
    valid: true,
    str: "2.5.19342813113834066795298815",
    ints: nil,
}, struct { raw: [byte], valid: boolean, str: string, ints: [uint64] } {
    raw: [255, 255, 255, 127],
    valid: true,
    str: "2.268435375",
    ints: [2, 268435375],
}, struct { raw: [byte], valid: boolean, str: string, ints: [uint64] } {
    raw: [0x87, 255, 255, 255, 127],
    valid: true,
    str: "2.2147483567",
    ints: [2, 2147483567],
}, struct { raw: [byte], valid: boolean, str: string, ints: [uint64] } {
    raw: [255, 127],
    valid: true,
    str: "2.16303",
    ints: [2, 16303],
}, struct { raw: [byte], valid: boolean, str: string, ints: [uint64] } {
    raw: [255, 255, 255, 255, 127],
    valid: true,
    str: "2.34359738287",
    ints: [2, 34359738287],
}, struct { raw: [byte], valid: boolean, str: string, ints: [uint64] } {
    raw: [255, 255, 255, 255, 255, 255, 255, 255, 127],
    valid: true,
    str: "2.9223372036854775727",
    ints: [2, 9223372036854775727],
}, struct { raw: [byte], valid: boolean, str: string, ints: [uint64] } {
    raw: [0x81, 255, 255, 255, 255, 255, 255, 255, 255, 127],
    valid: true,
    str: "2.18446744073709551535",
    ints: [2, 18446744073709551535],
}, struct { raw: [byte], valid: boolean, str: string, ints: [uint64] } {
    raw: [0x83, 255, 255, 255, 255, 255, 255, 255, 255, 127],
    valid: true,
    str: "2.36893488147419103151",
    ints: nil,
}, struct { raw: [byte], valid: boolean, str: string, ints: [uint64] } {
    raw: [255, 255, 255, 255, 255, 255, 255, 255, 255, 127],
    valid: true,
    str: "2.1180591620717411303343",
    ints: nil,
}, struct { raw: [byte], valid: boolean, str: string, ints: [uint64] } {
    raw: [255, 255, 255, 255, 255, 255, 255, 255, 255, 255, 255, 127],
    valid: true,
    str: "2.19342813113834066795298735",
    ints: nil,
}, struct { raw: [byte], valid: boolean, str: string, ints: [uint64] } {
    raw: [41, 0x80 | 66, 0x80 | 44, 0x80 | 11, 33],
    valid: true,
    str: "1.1.139134369",
    ints: [1, 1, 139134369],
}, struct { raw: [byte], valid: boolean, str: string, ints: [uint64] } {
    raw: [0x80 | 66, 0x80 | 44, 0x80 | 11, 33],
    valid: true,
    str: "2.139134289",
    ints: [2, 139134289],
}]

export function test_oid(mutable t: &testing::T) {
    for v in oid_tests {
        let (oid, mutable ok) = new_oid_from_der(v.raw)
        if ok != v.valid {
            t.common.errorf("newOIDFromDER(%v) = (%v, %v); want = (OID, %v)", v.raw, oid, ok, v.valid)
            continue
        }
        if not ok {
            continue
        }
        {
            let str = oid.string()
            if str != v.str {
                t.common.errorf("(%#v).String() = %v, want; %v", oid, str, v.str)
            }
        }
        let mutable asn1_oid: asn1::ObjectIdentifier = nil
        for v in v.ints {
            if v > math::MAX_INT32 {
                asn1_oid = nil
                break
            }
            asn1_oid = asn1_oid.appending(v as integer)
        }
        let mutable o: asn1::ObjectIdentifier = nil
        (o, ok) = oid.to_asn1_oid()
        {
            let should_ok = asn1_oid != nil
            if should_ok != ok {
                t.common.errorf("(%#v).toASN1OID() = (%v, %v); want = (%v, %v)", oid, o, ok, asn1_oid, should_ok)
                continue
            }
        }
        if asn1_oid != nil and not o.equal(asn1_oid) {
            t.common.errorf("(%#v).toASN1OID() = (%v, true); want = (%v, true)", oid, o, asn1_oid)
        }
        if v.ints != nil {
            let (oid2, err) = oid_from_ints(v.ints)
            if err != nil {
                t.common.errorf("OIDFromInts(%v) = (%v, %v); want = (%v, nil)", v.ints, oid2, err, oid)
            }
            if not oid2.equal(oid) {
                t.common.errorf("OIDFromInts(%v) = (%v, nil); want = (%v, nil)", v.ints, oid2, oid)
            }
        }
    }
}

export function test_invalid_oid(mutable t: &testing::T) {
    let cases: [struct { str: string, ints: [uint64] }] = [
        struct { str: string, ints: [uint64] } { str: "", ints: [] },
        struct { str: string, ints: [uint64] } { str: "1", ints: [1] },
        struct { str: string, ints: [uint64] } { str: "3", ints: [3] },
        struct { str: string, ints: [uint64] } { str: "3.100.200", ints: [3, 100, 200] },
        struct { str: string, ints: [uint64] } { str: "1.81", ints: [1, 81] },
        struct { str: string, ints: [uint64] } { str: "1.81.200", ints: [1, 81, 200] }
    ]
    for tt in cases {
        let (oid, mutable err) = oid_from_ints(tt.ints)
        if err == nil {
            t.common.errorf("OIDFromInts(%v) = (%v, %v); want = (OID{}, %v)", tt.ints, oid, err, err_invalid_oid)
        }
        let mutable oid2 = OID {}
        (oid2, err) = parse_oid(tt.str)
        if err == nil {
            t.common.errorf("ParseOID(%v) = (%v, %v); want = (OID{}, %v)", tt.str, oid2, err, err_invalid_oid)
        }
        let mutable oid3 = OID {}
        err = oid3.unmarshal_text(tt.str as [byte])
        if err == nil {
            t.common.errorf("(*OID).UnmarshalText(%v) = (%v, %v); want = (OID{}, %v)", tt.str, oid3, err, err_invalid_oid)
        }
    }
}

export function test_oid_equal(mutable t: &testing::T) {
    let cases: [struct { oid: OID, oid2: OID, eq: boolean }] = [
        struct { oid: OID, oid2: OID, eq: boolean } { oid: must_new_oid_from_ints([1, 2, 3]), oid2: must_new_oid_from_ints([1, 2, 3]), eq: true },
        struct { oid: OID, oid2: OID, eq: boolean } { oid: must_new_oid_from_ints([1, 2, 3]), oid2: must_new_oid_from_ints([1, 2, 4]), eq: false },
        struct { oid: OID, oid2: OID, eq: boolean } { oid: must_new_oid_from_ints([1, 2, 3]), oid2: must_new_oid_from_ints([1, 2, 3, 4]), eq: false },
        struct { oid: OID, oid2: OID, eq: boolean } { oid: must_new_oid_from_ints([2, 33, 22]), oid2: must_new_oid_from_ints([2, 33, 23]), eq: false },
        struct { oid: OID, oid2: OID, eq: boolean } { oid: OID {}, oid2: OID {}, eq: true },
        struct { oid: OID, oid2: OID, eq: boolean } { oid: OID {}, oid2: must_new_oid_from_ints([2, 33, 23]), eq: false }
    ]
    for tt in cases {
        {
            let eq = tt.oid.equal(tt.oid2)
            if eq != tt.eq {
                t.common.errorf("(%v).Equal(%v) = %v, want %v", tt.oid, tt.oid2, eq, tt.eq)
            }
        }
    }
}

export function test_oid_marshal(mutable t: &testing::T) {
    let mutable cases: [struct { in: string, out: OID, err: Error }] = [
        struct { in: string, out: OID, err: Error } { in: "", err: err_invalid_oid },
        struct { in: string, out: OID, err: Error } { in: "0", err: err_invalid_oid },
        struct { in: string, out: OID, err: Error } { in: "1", err: err_invalid_oid },
        struct { in: string, out: OID, err: Error } { in: ".1", err: err_invalid_oid },
        struct { in: string, out: OID, err: Error } { in: ".1.", err: err_invalid_oid },
        struct { in: string, out: OID, err: Error } { in: "1.", err: err_invalid_oid },
        struct { in: string, out: OID, err: Error } { in: "1..", err: err_invalid_oid },
        struct { in: string, out: OID, err: Error } { in: "1.2.", err: err_invalid_oid },
        struct { in: string, out: OID, err: Error } { in: "1.2.333.", err: err_invalid_oid },
        struct { in: string, out: OID, err: Error } { in: "1.2.333..", err: err_invalid_oid },
        struct { in: string, out: OID, err: Error } { in: "1.2..", err: err_invalid_oid },
        struct { in: string, out: OID, err: Error } { in: "+1.2", err: err_invalid_oid },
        struct { in: string, out: OID, err: Error } { in: "-1.2", err: err_invalid_oid },
        struct { in: string, out: OID, err: Error } { in: "1.-2", err: err_invalid_oid },
        struct { in: string, out: OID, err: Error } { in: "1.2.+333", err: err_invalid_oid }
    ]
    for v in oid_tests {
        let (oid, ok) = new_oid_from_der(v.raw)
        if not ok {
            continue
        }
        cases = cases.appending(struct { in: string, out: OID, err: Error } { in: v.str, out: oid, err: nil })
    }
    for tt in cases {
        let (o, mutable err) = parse_oid(tt.in)
        if err != tt.err {
            t.common.errorf("ParseOID(%q) = %v; want = %v", tt.in, err, tt.err)
            continue
        }
        let mutable o2 = OID {}
        err = o2.unmarshal_text(tt.in as [byte])
        if err != tt.err {
            t.common.errorf("(*OID).UnmarshalText(%q) = %v; want = %v", tt.in, err, tt.err)
            continue
        }
        if err != nil {
            continue
        }
        if not o.equal(tt.out) {
            t.common.errorf("(*OID).UnmarshalText(%q) = %v; want = %v", tt.in, o, tt.out)
            continue
        }
        if not o2.equal(tt.out) {
            t.common.errorf("ParseOID(%q) = %v; want = %v", tt.in, o2, tt.out)
            continue
        }
        let mutable marshalled: [byte] = nil
        (marshalled, err) = o.marshal_text()
        if marshalled as string != tt.in or err != nil {
            t.common.errorf("(%#v).MarshalText() = (%v, %v); want = (%v, nil)", o, marshalled as string, err, tt.in)
            continue
        }
        let mutable text_append = ([byte])::with_length(4)
        (text_append, err) = o.append_text(text_append)
        text_append = text_append[4..]
        if text_append as string != tt.in or err != nil {
            t.common.errorf("(%#v).AppendText() = (%v, %v); want = (%v, nil)", o, text_append as string, err, tt.in)
            continue
        }
        let mutable binary: [byte] = nil
        (binary, err) = o.marshal_binary()
        if err != nil {
            t.common.errorf("(%#v).MarshalBinary() = %v; want = nil", o, err)
        }
        let mutable o3 = OID {}
        {
            let err = o3.unmarshal_binary(binary)
            if err != nil {
                t.common.errorf("(*OID).UnmarshalBinary(%v) = %v; want = nil", binary, err)
            }
        }
        if not o3.equal(tt.out) {
            t.common.errorf("(*OID).UnmarshalBinary(%v) = %v; want = %v", binary, o3, tt.out)
            continue
        }
        let mutable binary_append = ([byte])::with_length(4)
        (binary_append, err) = o.append_binary(binary_append)
        binary_append = binary_append[4..]
        if err != nil {
            t.common.errorf("(%#v).AppendBinary() = %v; want = nil", o, err)
        }
        let mutable o4 = OID {}
        {
            let err = o4.unmarshal_binary(binary_append)
            if err != nil {
                t.common.errorf("(*OID).UnmarshalBinary(%v) = %v; want = nil", binary_append, err)
            }
        }
        if not o4.equal(tt.out) {
            t.common.errorf("(*OID).UnmarshalBinary(%v) = %v; want = %v", binary_append, o4, tt.out)
            continue
        }
    }
}

export function test_oid_equal_asn1_oid(mutable t: &testing::T) {
    let max_int32_plus_one = (math::MAX_INT32 as int64) + 1
    let cases: [struct { oid: OID, oid2: asn1::ObjectIdentifier, eq: boolean }] = [
        struct { oid: OID, oid2: asn1::ObjectIdentifier, eq: boolean } { oid: must_new_oid_from_ints([1, 2, 3]), oid2: [1, 2, 3], eq: true },
        struct { oid: OID, oid2: asn1::ObjectIdentifier, eq: boolean } { oid: must_new_oid_from_ints([1, 2, 3]), oid2: [1, 2, 4], eq: false },
        struct { oid: OID, oid2: asn1::ObjectIdentifier, eq: boolean } { oid: must_new_oid_from_ints([1, 2, 3]), oid2: [1, 2, 3, 4], eq: false },
        struct { oid: OID, oid2: asn1::ObjectIdentifier, eq: boolean } { oid: must_new_oid_from_ints([1, 33, 22]), oid2: [1, 33, 23], eq: false },
        struct { oid: OID, oid2: asn1::ObjectIdentifier, eq: boolean } { oid: must_new_oid_from_ints([1, 33, 23]), oid2: [1, 33, 22], eq: false },
        struct { oid: OID, oid2: asn1::ObjectIdentifier, eq: boolean } { oid: must_new_oid_from_ints([1, 33, 127]), oid2: [1, 33, 127], eq: true },
        struct { oid: OID, oid2: asn1::ObjectIdentifier, eq: boolean } { oid: must_new_oid_from_ints([1, 33, 128]), oid2: [1, 33, 127], eq: false },
        struct { oid: OID, oid2: asn1::ObjectIdentifier, eq: boolean } { oid: must_new_oid_from_ints([1, 33, 128]), oid2: [1, 33, 128], eq: true },
        struct { oid: OID, oid2: asn1::ObjectIdentifier, eq: boolean } { oid: must_new_oid_from_ints([1, 33, 129]), oid2: [1, 33, 129], eq: true },
        struct { oid: OID, oid2: asn1::ObjectIdentifier, eq: boolean } { oid: must_new_oid_from_ints([1, 33, 128]), oid2: [1, 33, 129], eq: false },
        struct { oid: OID, oid2: asn1::ObjectIdentifier, eq: boolean } { oid: must_new_oid_from_ints([1, 33, 129]), oid2: [1, 33, 128], eq: false },
        struct { oid: OID, oid2: asn1::ObjectIdentifier, eq: boolean } { oid: must_new_oid_from_ints([1, 33, 255]), oid2: [1, 33, 255], eq: true },
        struct { oid: OID, oid2: asn1::ObjectIdentifier, eq: boolean } { oid: must_new_oid_from_ints([1, 33, 256]), oid2: [1, 33, 256], eq: true },
        struct { oid: OID, oid2: asn1::ObjectIdentifier, eq: boolean } { oid: must_new_oid_from_ints([2, 33, 257]), oid2: [2, 33, 256], eq: false },
        struct { oid: OID, oid2: asn1::ObjectIdentifier, eq: boolean } { oid: must_new_oid_from_ints([2, 33, 256]), oid2: [2, 33, 257], eq: false },
        struct { oid: OID, oid2: asn1::ObjectIdentifier, eq: boolean } { oid: must_new_oid_from_ints([1, 33]), oid2: [1, 33, math::MAX_INT32], eq: false },
        struct { oid: OID, oid2: asn1::ObjectIdentifier, eq: boolean } { oid: must_new_oid_from_ints([1, 33, math::MAX_INT32]), oid2: [1, 33], eq: false },
        struct { oid: OID, oid2: asn1::ObjectIdentifier, eq: boolean } { oid: must_new_oid_from_ints([1, 33, math::MAX_INT32]), oid2: [1, 33, math::MAX_INT32], eq: true },
        struct { oid: OID, oid2: asn1::ObjectIdentifier, eq: boolean } { oid: must_new_oid_from_ints([1, 33, math::MAX_INT32 + 1]), oid2: [1, 33, max_int32_plus_one as integer], eq: false },
        struct { oid: OID, oid2: asn1::ObjectIdentifier, eq: boolean } { oid: must_new_oid_from_ints([1, 33, 256]), oid2: [], eq: false },
        struct { oid: OID, oid2: asn1::ObjectIdentifier, eq: boolean } { oid: OID {}, oid2: [1, 33, 256], eq: false },
        struct { oid: OID, oid2: asn1::ObjectIdentifier, eq: boolean } { oid: OID {}, oid2: [], eq: false }
    ]
    for tt in cases {
        {
            let eq = tt.oid.equal_asn1_oid(tt.oid2)
            if eq != tt.eq {
                t.common.errorf("(%v).EqualASN1OID(%v) = %v, want %v", tt.oid, tt.oid2, eq, tt.eq)
            }
        }
    }
}

export function test_oid_unmarshal_binary(mutable t: &testing::T) {
    for tt in oid_tests {
        let mutable o = OID {}
        let err = o.unmarshal_binary(tt.raw)
        let mutable expect_err = err_invalid_oid
        if tt.valid {
            expect_err = nil
        }
        if err != expect_err {
            t.common.errorf("(o *OID).UnmarshalBinary(%v) = %v; want = %v; (o = %v)", tt.raw, err, expect_err, o)
        }
    }
}

export function benchmark_oid_marshal_unmarshal_text(mutable b: &testing::B) {
    let oid = must_new_oid_from_ints([1, 2, 3, 9999, 1024])
    for _ in 0..<b.n {
        let (text, err) = oid.marshal_text()
        if err != nil {
            b.common.fatal(err)
        }
        let mutable o = OID {}
        {
            let err = o.unmarshal_text(text)
            if err != nil {
                b.common.fatal(err)
            }
        }
    }
}

export function test_oid_from_asn1_oid(mutable t: &testing::T) {
    let negative_component_oid = [-1]
    let (_, mutable err) = oid_from_asn1_oid(negative_component_oid)
    if err == nil or err.error() != "x509: OID components must be non-negative" {
        t.common.fatalf("OIDFromASN1OID() = %v; want = \"x509: OID components must be non-negative\"", err)
    }
    let short_oid = [1]
    (_, err) = oid_from_asn1_oid(short_oid)
    if err == nil or err != err_invalid_oid {
        t.common.fatalf("OIDFromASN1OID() = %v; want = %q", err, err_invalid_oid)
    }
    let invalid_oid_first_component = [255, 1]
    (_, err) = oid_from_asn1_oid(invalid_oid_first_component)
    if err == nil or err != err_invalid_oid {
        t.common.fatalf("OIDFromASN1OID() = %v; want = %q", err, err_invalid_oid)
    }
    let invalid_oid_second_component = [1, 255]
    (_, err) = oid_from_asn1_oid(invalid_oid_second_component)
    if err == nil or err != err_invalid_oid {
        t.common.fatalf("OIDFromASN1OID() = %v; want = %q", err, err_invalid_oid)
    }
}

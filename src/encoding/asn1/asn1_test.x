// Copyright 2009 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// X 0.0.1 — src/encoding/asn1/asn1_test.x
module asn1

import bytes
import encoding.hex
import errors
import fmt
import math
import math.big
import reflect
import runtime
import strings
import testing
import time

struct BoolTest {
    in: [byte],
    ok: boolean,
    out: boolean,
}

let bool_test_data: [BoolTest] = [
    BoolTest { in: [0x00], ok: true, out: false },
    BoolTest { in: [0xff], ok: true, out: true },
    BoolTest { in: [0x00, 0x00], ok: false, out: false },
    BoolTest { in: [0xff, 0xff], ok: false, out: false },
    BoolTest { in: [0x01], ok: false, out: false }
]

export function test_parse_bool(mutable t: &testing::T) {
    for (i, test) in bool_test_data {
        let (ret, err) = parse_bool(test.in)
        if (err == nil) != test.ok {
            t.errorf("#%d: Incorrect error result (did fail? %v, expected: %v)", i, err == nil, test.ok)
        }
        if test.ok and ret != test.out {
            t.errorf("#%d: Bad result: %v (expected %v)", i, ret, test.out)
        }
    }
}

struct Int64Test {
    in: [byte],
    ok: boolean,
    out: int64,
}

let int64_test_data: [Int64Test] = [
    Int64Test { in: [0x00], ok: true, out: 0 }, Int64Test { in: [0x7f], ok: true, out: 127 },
    Int64Test { in: [0x00, 0x80], ok: true, out: 128 },
    Int64Test { in: [0x01, 0x00], ok: true, out: 256 },
    Int64Test { in: [0x80], ok: true, out: -128 },
    Int64Test { in: [0xff, 0x7f], ok: true, out: -129 },
    Int64Test { in: [0xff], ok: true, out: -1 },
    Int64Test { in: [0x80, 0x00, 0x00, 0x00, 0x00, 0x00, 0x00, 0x00], ok: true, out: -9223372036854775808 },
    Int64Test { in: [0x80, 0x00, 0x00, 0x00, 0x00, 0x00, 0x00, 0x00, 0x00], ok: false, out: 0 },
    Int64Test { in: ([byte])::with_length(0), ok: false, out: 0 },
    Int64Test { in: [0x00, 0x7f], ok: false, out: 0 },
    Int64Test { in: [0xff, 0xf0], ok: false, out: 0 }
]

export function test_parse_int64(mutable t: &testing::T) {
    for (i, test) in int64_test_data {
        let (ret, err) = parse_int64(test.in)
        if (err == nil) != test.ok {
            t.errorf("#%d: Incorrect error result (did fail? %v, expected: %v)", i, err == nil, test.ok)
        }
        if test.ok and ret != test.out {
            t.errorf("#%d: Bad result: %v (expected %v)", i, ret, test.out)
        }
    }
}

struct Int32Test {
    in: [byte],
    ok: boolean,
    out: int32,
}

let int32_test_data: [Int32Test] = [
    Int32Test { in: [0x00], ok: true, out: 0 }, Int32Test { in: [0x7f], ok: true, out: 127 },
    Int32Test { in: [0x00, 0x80], ok: true, out: 128 },
    Int32Test { in: [0x01, 0x00], ok: true, out: 256 },
    Int32Test { in: [0x80], ok: true, out: -128 },
    Int32Test { in: [0xff, 0x7f], ok: true, out: -129 },
    Int32Test { in: [0xff], ok: true, out: -1 },
    Int32Test { in: [0x80, 0x00, 0x00, 0x00], ok: true, out: -2147483648 },
    Int32Test { in: [0x80, 0x00, 0x00, 0x00, 0x00], ok: false, out: 0 },
    Int32Test { in: ([byte])::with_length(0), ok: false, out: 0 },
    Int32Test { in: [0x00, 0x7f], ok: false, out: 0 },
    Int32Test { in: [0xff, 0xf0], ok: false, out: 0 }
]

export function test_parse_int32(mutable t: &testing::T) {
    for (i, test) in int32_test_data {
        let (ret, err) = parse_int32(test.in)
        if (err == nil) != test.ok {
            t.errorf("#%d: Incorrect error result (did fail? %v, expected: %v)", i, err == nil, test.ok)
        }
        if test.ok and ret != test.out {
            t.errorf("#%d: Bad result: %v (expected %v)", i, ret, test.out)
        }
    }
}

let big_int_tests: [struct { in: [byte], ok: boolean, base10: string }] = [
    struct { in: [byte], ok: boolean, base10: string } { in: [0xff], ok: true, base10: "-1" },
    struct { in: [byte], ok: boolean, base10: string } { in: [0x00], ok: true, base10: "0" },
    struct { in: [byte], ok: boolean, base10: string } { in: [0x01], ok: true, base10: "1" },
    struct { in: [byte], ok: boolean, base10: string } { in: [0x00, 0xff], ok: true, base10: "255" },
    struct { in: [byte], ok: boolean, base10: string } { in: [0xff, 0x00], ok: true, base10: "-256" },
    struct { in: [byte], ok: boolean, base10: string } { in: [0x01, 0x00], ok: true, base10: "256" },
    struct { in: [byte], ok: boolean, base10: string } { in: ([byte])::with_length(0), ok: false, base10: "" },
    struct { in: [byte], ok: boolean, base10: string } { in: [0x00, 0x7f], ok: false, base10: "" },
    struct { in: [byte], ok: boolean, base10: string } { in: [0xff, 0xf0], ok: false, base10: "" }
]

export function test_parse_big_int(mutable t: &testing::T) {
    for (i, test) in big_int_tests {
        let (mutable ret, err) = parse_big_int(test.in)
        if (err == nil) != test.ok {
            t.errorf("#%d: Incorrect error result (did fail? %v, expected: %v)", i, err == nil, test.ok)
        }
        if test.ok {
            if ret.string() != test.base10 {
                t.errorf("#%d: bad result from %x, got %s want %s", i, test.in, ret.string(), test.base10)
            }
            let (e, err) = make_big_int(ret)
            if err != nil {
                t.errorf("%d: err=%q", i, err)
                continue
            }
            let result = ([byte])::with_length(e.len())
            e.encode(result)
            if not bytes::equal(result, test.in) {
                t.errorf("#%d: got %x from marshaling %s, want %x", i, result, ret, test.in)
            }
        }
    }
}

struct BitStringTest {
    in: [byte],
    ok: boolean,
    out: [byte],
    bit_length: integer,
}

let bit_string_test_data: [BitStringTest] = [
    BitStringTest { in: ([byte])::with_length(0), ok: false, out: ([byte])::with_length(0), bit_length: 0 },
    BitStringTest { in: [0x00], ok: true, out: ([byte])::with_length(0), bit_length: 0 },
    BitStringTest { in: [0x07, 0x00], ok: true, out: [0x00], bit_length: 1 },
    BitStringTest { in: [0x07, 0x01], ok: false, out: ([byte])::with_length(0), bit_length: 0 },
    BitStringTest { in: [0x07, 0x40], ok: false, out: ([byte])::with_length(0), bit_length: 0 },
    BitStringTest { in: [0x08, 0x00], ok: false, out: ([byte])::with_length(0), bit_length: 0 }
]

export function test_bit_string(mutable t: &testing::T) {
    for (i, test) in bit_string_test_data {
        let (ret, err) = parse_bit_string(test.in)
        if (err == nil) != test.ok {
            t.errorf("#%d: Incorrect error result (did fail? %v, expected: %v)", i, err == nil, test.ok)
        }
        if err == nil {
            if test.bit_length != ret.bit_length or not bytes::equal(ret.bytes, test.out) {
                t.errorf("#%d: Bad result: %v (expected %v %v)", i, ret, test.out, test.bit_length)
            }
        }
    }
}

export function test_bit_string_at(mutable t: &testing::T) {
    let bs = BitString { bytes: [0x82, 0x40], bit_length: 16 }
    if bs.at(0) != 1 {
        t.error("#1: Failed")
    }
    if bs.at(1) != 0 {
        t.error("#2: Failed")
    }
    if bs.at(6) != 1 {
        t.error("#3: Failed")
    }
    if bs.at(9) != 1 {
        t.error("#4: Failed")
    }
    if bs.at(-1) != 0 {
        t.error("#5: Failed")
    }
    if bs.at(17) != 0 {
        t.error("#6: Failed")
    }
}

struct BitStringRightAlignTest {
    in: [byte],
    inlen: integer,
    out: [byte],
}

let bit_string_right_align_tests: [BitStringRightAlignTest] = [
    BitStringRightAlignTest { in: [0x80], inlen: 1, out: [0x01] },
    BitStringRightAlignTest { in: [0x80, 0x80], inlen: 9, out: [0x01, 0x01] },
    BitStringRightAlignTest { in: ([byte])::with_length(0), inlen: 0, out: ([byte])::with_length(0) },
    BitStringRightAlignTest { in: [0xce], inlen: 8, out: [0xce] },
    BitStringRightAlignTest { in: [0xce, 0x47], inlen: 16, out: [0xce, 0x47] },
    BitStringRightAlignTest { in: [0x34, 0x50], inlen: 12, out: [0x03, 0x45] }
]

export function test_bit_string_right_align(mutable t: &testing::T) {
    for (i, test) in bit_string_right_align_tests {
        let bs = BitString { bytes: test.in, bit_length: test.inlen }
        let out = bs.right_align()
        if not bytes::equal(out, test.out) {
            t.errorf("#%d got: %x want: %x", i, out, test.out)
        }
    }
}

struct ObjectIdentifierTest {
    in: [byte],
    ok: boolean,
    out: ObjectIdentifier,
}

let object_identifier_test_data: [ObjectIdentifierTest] = [
    ObjectIdentifierTest { in: ([byte])::with_length(0), ok: false, out: ([integer])::with_length(0) },
    ObjectIdentifierTest { in: [85], ok: true, out: ([integer]) { 2, 5 } },
    ObjectIdentifierTest { in: [85, 0x02], ok: true, out: ([integer]) { 2, 5, 2 } },
    ObjectIdentifierTest { in: [85, 0x02, 0xc0, 0x00], ok: true, out: ([integer]) { 2, 5, 2, 0x2000 } },
    ObjectIdentifierTest { in: [0x81, 0x34, 0x03], ok: true, out: ([integer]) { 2, 100, 3 } },
    ObjectIdentifierTest { in: [85, 0x02, 0xc0, 0x80, 0x80, 0x80, 0x80], ok: false, out: ([integer])::with_length(0) }
]

export function test_object_identifier(mutable t: &testing::T) {
    for (i, test) in object_identifier_test_data {
        let (ret, err) = parse_object_identifier(test.in)
        if (err == nil) != test.ok {
            t.errorf("#%d: Incorrect error result (did fail? %v, expected: %v)", i, err == nil, test.ok)
        }
        if err == nil {
            if not reflect::deep_equal(test.out, ret) {
                t.errorf("#%d: Bad result: %v (expected %v)", i, ret, test.out)
            }
        }
    }
    {
        let s = (([integer]) { 1, 2, 3, 4 } as ObjectIdentifier).string()
        if s != "1.2.3.4" {
            t.errorf("bad ObjectIdentifier.String(). Got %s, want 1.2.3.4", s)
        }
    }
}

struct TimeTest {
    in: string,
    ok: boolean,
    out: time::Time,
}

let utc_test_data: [TimeTest] = [
    TimeTest { in: "910506164540-0700", ok: true, out: time::date(1991, 0o5, 0o6, 16, 45, 40, 0, time::fixed_zone("", -7 * 60 * 60)) },
    TimeTest { in: "910506164540+0730", ok: true, out: time::date(1991, 0o5, 0o6, 16, 45, 40, 0, time::fixed_zone("", 7 * 60 * 60 + 30 * 60)) },
    TimeTest { in: "910506234540Z", ok: true, out: time::date(1991, 0o5, 0o6, 23, 45, 40, 0, time::utc) },
    TimeTest { in: "9105062345Z", ok: true, out: time::date(1991, 0o5, 0o6, 23, 45, 0, 0, time::utc) },
    TimeTest { in: "5105062345Z", ok: true, out: time::date(1951, 0o5, 0o6, 23, 45, 0, 0, time::utc) },
    TimeTest { in: "a10506234540Z", ok: false, out: time::Time {} },
    TimeTest { in: "91a506234540Z", ok: false, out: time::Time {} },
    TimeTest { in: "9105a6234540Z", ok: false, out: time::Time {} },
    TimeTest { in: "910506a34540Z", ok: false, out: time::Time {} },
    TimeTest { in: "910506334a40Z", ok: false, out: time::Time {} },
    TimeTest { in: "91050633444aZ", ok: false, out: time::Time {} },
    TimeTest { in: "910506334461Z", ok: false, out: time::Time {} },
    TimeTest { in: "910506334400Za", ok: false, out: time::Time {} },
    TimeTest { in: "000100000000Z", ok: false, out: time::Time {} },
    TimeTest { in: "101302030405Z", ok: false, out: time::Time {} },
    TimeTest { in: "100002030405Z", ok: false, out: time::Time {} },
    TimeTest { in: "100100030405Z", ok: false, out: time::Time {} },
    TimeTest { in: "100132030405Z", ok: false, out: time::Time {} },
    TimeTest { in: "100231030405Z", ok: false, out: time::Time {} },
    TimeTest { in: "100102240405Z", ok: false, out: time::Time {} },
    TimeTest { in: "100102036005Z", ok: false, out: time::Time {} },
    TimeTest { in: "100102030460Z", ok: false, out: time::Time {} },
    TimeTest { in: "-100102030410Z", ok: false, out: time::Time {} },
    TimeTest { in: "10-0102030410Z", ok: false, out: time::Time {} },
    TimeTest { in: "10-0002030410Z", ok: false, out: time::Time {} },
    TimeTest { in: "1001-02030410Z", ok: false, out: time::Time {} },
    TimeTest { in: "100102-030410Z", ok: false, out: time::Time {} },
    TimeTest { in: "10010203-0410Z", ok: false, out: time::Time {} },
    TimeTest { in: "1001020304-10Z", ok: false, out: time::Time {} }
]

export function test_utc_time(mutable t: &testing::T) {
    for (i, test) in utc_test_data {
        let (ret, err) = parse_utc_time(test.in as [byte])
        if err != nil {
            if test.ok {
                t.errorf("#%d: parseUTCTime(%q) = error %v", i, test.in, err)
            }
            continue
        }
        if not test.ok {
            t.errorf("#%d: parseUTCTime(%q) succeeded, should have failed", i, test.in)
            continue
        }
        const FORMAT = "Jan _2 15:04:05 -0700 2006"
        let have = ret.format(FORMAT)
        let want = test.out.format(FORMAT)
        if have != want {
            t.errorf("#%d: parseUTCTime(%q) = %s, want %s", i, test.in, have, want)
        }
    }
}

let generalized_time_test_data: [TimeTest] = [
    TimeTest { in: "20100102030405Z", ok: true, out: time::date(2010, 0o1, 0o2, 0o3, 0o4, 0o5, 0, time::utc) },
    TimeTest { in: "20100102030405", ok: false, out: time::Time {} },
    TimeTest { in: "20100102030405.123456Z", ok: true, out: time::date(2010, 0o1, 0o2, 0o3, 0o4, 0o5, 123456e3, time::utc) },
    TimeTest { in: "20100102030405.123456", ok: false, out: time::Time {} },
    TimeTest { in: "20100102030405.Z", ok: false, out: time::Time {} },
    TimeTest { in: "20100102030405.", ok: false, out: time::Time {} },
    TimeTest { in: "20100102030405+0607", ok: true, out: time::date(2010, 0o1, 0o2, 0o3, 0o4, 0o5, 0, time::fixed_zone("", 6 * 60 * 60 + 7 * 60)) },
    TimeTest { in: "20100102030405-0607", ok: true, out: time::date(2010, 0o1, 0o2, 0o3, 0o4, 0o5, 0, time::fixed_zone("", -6 * 60 * 60 - 7 * 60)) },
    TimeTest { in: "00000100000000Z", ok: false, out: time::Time {} },
    TimeTest { in: "20101302030405Z", ok: false, out: time::Time {} },
    TimeTest { in: "20100002030405Z", ok: false, out: time::Time {} },
    TimeTest { in: "20100100030405Z", ok: false, out: time::Time {} },
    TimeTest { in: "20100132030405Z", ok: false, out: time::Time {} },
    TimeTest { in: "20100231030405Z", ok: false, out: time::Time {} },
    TimeTest { in: "20100102240405Z", ok: false, out: time::Time {} },
    TimeTest { in: "20100102036005Z", ok: false, out: time::Time {} },
    TimeTest { in: "20100102030460Z", ok: false, out: time::Time {} },
    TimeTest { in: "-20100102030410Z", ok: false, out: time::Time {} },
    TimeTest { in: "2010-0102030410Z", ok: false, out: time::Time {} },
    TimeTest { in: "2010-0002030410Z", ok: false, out: time::Time {} },
    TimeTest { in: "201001-02030410Z", ok: false, out: time::Time {} },
    TimeTest { in: "20100102-030410Z", ok: false, out: time::Time {} },
    TimeTest { in: "2010010203-0410Z", ok: false, out: time::Time {} },
    TimeTest { in: "201001020304-10Z", ok: false, out: time::Time {} }
]

export function test_generalized_time(mutable t: &testing::T) {
    for (i, test) in generalized_time_test_data {
        let (ret, err) = parse_generalized_time(test.in as [byte])
        if (err == nil) != test.ok {
            t.errorf("#%d: Incorrect error result (did fail? %v, expected: %v)", i, err == nil, test.ok)
        }
        if err == nil {
            if not reflect::deep_equal(test.out, ret) {
                t.errorf("#%d: Bad result: %q → %v (expected %v)", i, test.in, ret, test.out)
            }
        }
    }
}

struct TagAndLengthTest {
    in: [byte],
    ok: boolean,
    out: TagAndLength,
}

let tag_and_length_data: [TagAndLengthTest] = [
    TagAndLengthTest { in: [0x80, 0x01], ok: true, out: TagAndLength { class: 2, tag: 0, length: 1, is_compound: false } },
    TagAndLengthTest { in: [0xa0, 0x01], ok: true, out: TagAndLength { class: 2, tag: 0, length: 1, is_compound: true } },
    TagAndLengthTest { in: [0x02, 0x00], ok: true, out: TagAndLength { class: 0, tag: 2, length: 0, is_compound: false } },
    TagAndLengthTest { in: [0xfe, 0x00], ok: true, out: TagAndLength { class: 3, tag: 30, length: 0, is_compound: true } },
    TagAndLengthTest { in: [0x1f, 0x1f, 0x00], ok: true, out: TagAndLength { class: 0, tag: 31, length: 0, is_compound: false } },
    TagAndLengthTest { in: [0x1f, 0x81, 0x00, 0x00], ok: true, out: TagAndLength { class: 0, tag: 128, length: 0, is_compound: false } },
    TagAndLengthTest { in: [0x1f, 0x81, 0x80, 0x01, 0x00], ok: true, out: TagAndLength { class: 0, tag: 0x4001, length: 0, is_compound: false } },
    TagAndLengthTest { in: [0x00, 0x81, 0x80], ok: true, out: TagAndLength { class: 0, tag: 0, length: 128, is_compound: false } },
    TagAndLengthTest { in: [0x00, 0x82, 0x01, 0x00], ok: true, out: TagAndLength { class: 0, tag: 0, length: 256, is_compound: false } },
    TagAndLengthTest { in: [0x00, 0x83, 0x01, 0x00], ok: false, out: TagAndLength {} },
    TagAndLengthTest { in: [0x1f, 0x85], ok: false, out: TagAndLength {} },
    TagAndLengthTest { in: [0x30, 0x80], ok: false, out: TagAndLength {} },
    TagAndLengthTest { in: [0xa0, 0x82, 0x00, 0xff], ok: false, out: TagAndLength {} },
    TagAndLengthTest { in: [0xa0, 0x84, 0x7f, 0xff, 0xff, 0xff], ok: true, out: TagAndLength { class: 2, tag: 0, length: 0x7fffffff, is_compound: true } },
    TagAndLengthTest { in: [0xa0, 0x84, 0x80, 0x00, 0x00, 0x00], ok: false, out: TagAndLength {} },
    TagAndLengthTest { in: [0xa0, 0x81, 0x7f], ok: false, out: TagAndLength {} },
    TagAndLengthTest { in: [0x1f, 0x88, 0x80, 0x80, 0x80, 0x00, 0x00], ok: false, out: TagAndLength {} },
    TagAndLengthTest { in: [0x1f, 0x87, 0xFF, 0xFF, 0xFF, 0x7F, 0x00], ok: true, out: TagAndLength { tag: math::MAX_INT32 } },
    TagAndLengthTest { in: [0x1f, 0x1e, 0x00], ok: false, out: TagAndLength {} }
]

export function test_parse_tag_and_length(mutable t: &testing::T) {
    for (i, test) in tag_and_length_data {
        let (tag_and_length, _, err) = parse_tag_and_length(test.in, 0)
        if (err == nil) != test.ok {
            t.errorf("#%d: Incorrect error result (did pass? %v, expected: %v)", i, err == nil, test.ok)
        }
        if err == nil and not reflect::deep_equal(test.out, tag_and_length) {
            t.errorf("#%d: Bad result: %v (expected %v)", i, tag_and_length, test.out)
        }
    }
}

struct ParseFieldParametersTest {
    in: string,
    out: FieldParameters,
}

function new_int(mutable n: integer) -> &integer {
    return &n
}

function new_int64(mutable n: int64) -> &int64 {
    return &n
}

function new_string(mutable s: string) -> &string {
    return &s
}

function new_bool(mutable b: boolean) -> &boolean {
    return &b
}

let parse_field_parameters_test_data: [ParseFieldParametersTest] = [ParseFieldParametersTest { in: "", out: FieldParameters {} }, ParseFieldParametersTest { in: "ia5", out: FieldParameters { string_type: TAG_IA5_STRING } }, ParseFieldParametersTest { in: "generalized", out: FieldParameters { time_type: TAG_GENERALIZED_TIME } }, ParseFieldParametersTest { in: "utc", out: FieldParameters { time_type: TAG_UTC_TIME } }, ParseFieldParametersTest { in: "printable", out: FieldParameters { string_type: TAG_PRINTABLE_STRING } }, ParseFieldParametersTest { in: "numeric", out: FieldParameters { string_type: TAG_NUMERIC_STRING } }, ParseFieldParametersTest { in: "optional", out: FieldParameters { optional: true } }, ParseFieldParametersTest { in: "explicit", out: FieldParameters { explicit: true, tag: &integer::zero() } }, ParseFieldParametersTest { in: "application", out: FieldParameters { application: true, tag: &integer::zero() } }, ParseFieldParametersTest { in: "private", out: FieldParameters { private: true, tag: &integer::zero() } }, ParseFieldParametersTest { in: "optional,explicit", out: FieldParameters { optional: true, explicit: true, tag: &integer::zero() } }, ParseFieldParametersTest { in: "default:42", out: FieldParameters { default_value: new_int64(42) } }, ParseFieldParametersTest { in: "tag:17", out: FieldParameters { tag: new_int(17) } }, ParseFieldParametersTest { in: "optional,explicit,default:42,tag:17", out: FieldParameters { optional: true, explicit: true, default_value: new_int64(42), tag: new_int(17) } }, ParseFieldParametersTest { in: "optional,explicit,default:42,tag:17,rubbish1", out: FieldParameters {
    optional: true,
    explicit: true,
    application: false,
    default_value: new_int64(42),
    tag: new_int(17),
    string_type: 0,
    time_type: 0,
    set: false,
    omit_empty: false,
} }, ParseFieldParametersTest { in: "set", out: FieldParameters { set: true } }]

export function test_parse_field_parameters(mutable t: &testing::T) {
    for (i, test) in parse_field_parameters_test_data {
        let f = parse_field_parameters(test.in)
        if not reflect::deep_equal(f, test.out) {
            t.errorf("#%d: Bad result: %v (expected %v)", i, f, test.out)
        }
    }
}

export struct TestObjectIdentifierStruct {
    export oid: ObjectIdentifier,
}

export struct TestContextSpecificTags {
    export a: integer `asn1:"tag:1"`,
}

export struct TestContextSpecificTags2 {
    export a: integer `asn1:"explicit,tag:1"`,
    export b: integer,
}

export struct TestContextSpecificTags3 {
    export s: string `asn1:"tag:1,utf8"`,
}

export struct TestElementsAfterString {
    export s: string,
    export a: integer,
    export b: integer,
}

export struct TestBigInt {
    export x: &big::Int,
}

export struct TestSet {
    export ints: [integer] `asn1:"set"`,
}

let unmarshal_test_data: [struct { in: [byte], out: any }] = [
    struct { in: [byte], out: any } { in: [0x02, 0x01, 0x42], out: new_int(0x42) },
    struct { in: [byte], out: any } { in: [0x05, 0x00], out: &RawValue { class: 0, tag: 5, is_compound: false, bytes: ([byte])::with_length(0), full_bytes: [0x05, 0x00] } },
    struct { in: [byte], out: any } { in: [0x30, 0x08, 0x06, 0x06, 0x2a, 0x86, 0x48, 0x86, 0xf7, 0x0d], out: &TestObjectIdentifierStruct { oid: ([integer]) { 1, 2, 840, 113549 } } },
    struct { in: [byte], out: any } { in: [0x03, 0x04, 0x06, 0x6e, 0x5d, 0xc0], out: &BitString { bytes: [110, 93, 192], bit_length: 18 } },
    struct { in: [byte], out: any } { in: [0x30, 0x09, 0x02, 0x01, 0x01, 0x02, 0x01, 0x02, 0x02, 0x01, 0x03], out: &([integer]) { 1, 2, 3 } },
    struct { in: [byte], out: any } { in: [0x02, 0x01, 0x10], out: new_int(16) },
    struct { in: [byte], out: any } { in: [0x13, 0x04, 't', 'e', 's', 't'], out: new_string("test") },
    struct { in: [byte], out: any } { in: [0x16, 0x04, 't', 'e', 's', 't'], out: new_string("test") },
    struct { in: [byte], out: any } { in: [0x13, 0x05, 't', 'e', 's', 't', '&'], out: new_string("test&") },
    struct { in: [byte], out: any } { in: [0x16, 0x04, 't', 'e', 's', 't'], out: &RawValue { class: 0, tag: 22, is_compound: false, bytes: "test" as [byte], full_bytes: "\x16\x04test" as [byte] } },
    struct { in: [byte], out: any } { in: [0x04, 0x04, 1, 2, 3, 4], out: &RawValue { class: 0, tag: 4, is_compound: false, bytes: [1, 2, 3, 4], full_bytes: [4, 4, 1, 2, 3, 4] } },
    struct { in: [byte], out: any } { in: [0x30, 0x03, 0x81, 0x01, 0x01], out: &TestContextSpecificTags { a: 1 } },
    struct { in: [byte], out: any } { in: [0x30, 0x08, 0xa1, 0x03, 0x02, 0x01, 0x01, 0x02, 0x01, 0x02], out: &TestContextSpecificTags2 { a: 1, b: 2 } },
    struct { in: [byte], out: any } { in: [0x30, 0x03, 0x81, 0x01, '@'], out: &TestContextSpecificTags3 { s: "@" } },
    struct { in: [byte], out: any } { in: [0x01, 0x01, 0x00], out: new_bool(false) },
    struct { in: [byte], out: any } { in: [0x01, 0x01, 0xff], out: new_bool(true) },
    struct { in: [byte], out: any } { in: [0x30, 0x0b, 0x13, 0x03, 0x66, 0x6f, 0x6f, 0x02, 0x01, 0x22, 0x02, 0x01, 0x33], out: &TestElementsAfterString { s: "foo", a: 0x22, b: 0x33 } },
    struct { in: [byte], out: any } { in: [0x30, 0x05, 0x02, 0x03, 0x12, 0x34, 0x56], out: &TestBigInt { x: big::new_int(0x123456) } },
    struct { in: [byte], out: any } { in: [0x30, 0x0b, 0x31, 0x09, 0x02, 0x01, 0x01, 0x02, 0x01, 0x02, 0x02, 0x01, 0x03], out: &TestSet { ints: [1, 2, 3] } },
    struct { in: [byte], out: any } { in: [0x12, 0x0b, '0', '1', '2', '3', '4', '5', '6', '7', '8', '9', ' '], out: new_string("0123456789 ") },
    struct { in: [byte], out: any } { in: [0x14, 0x03, 0xbf, 0x61, 0x3f], out: new_string("¿a?") }
]

export function test_unmarshal(mutable t: &testing::T) {
    for (i, test) in unmarshal_test_data {
        let pv = reflect::new(reflect::type_of(test.out).elem())
        let val = pv.interface()
        let (_, err) = unmarshal(test.in, val)
        if err != nil {
            t.errorf("Unmarshal failed at index %d %v", i, err)
        }
        if not reflect::deep_equal(val, test.out) {
            t.errorf("#%d:\nhave %#v\nwant %#v", i, val, test.out)
        }
    }
}

export function test_unmarshal_with_nil_or_non_pointer(mutable t: &testing::T) {
    let tests: [struct { b: [byte], v: any, want: string }] = [struct { b: [byte], v: any, want: string } { b: [0x05, 0x00], v: nil, want: "asn1: Unmarshal recipient value is nil" }, struct { b: [byte], v: any, want: string } { b: [0x05, 0x00], v: RawValue {}, want: "asn1: Unmarshal recipient value is non-pointer asn1.RawValue" }, struct { b: [byte], v: any, want: string } { b: [0x05, 0x00], v: nil as &RawValue, want: "asn1: Unmarshal recipient value is nil *asn1.RawValue" }]
    for test in tests {
        let (_, err) = unmarshal(test.b, test.v)
        if err == nil {
            t.errorf("Unmarshal expecting error, got nil")
            continue
        }
        {
            let g = err.error()
            let w = test.want
            if g != w {
                t.errorf("InvalidUnmarshalError mismatch\nGot:  %q\nWant: %q", g, w)
            }
        }
    }
}

export struct Certificate {
    export tbs_certificate: TBSCertificate,
    export signature_algorithm: AlgorithmIdentifier,
    export signature_value: BitString,
}

export struct TBSCertificate {
    export version: integer `asn1:"optional,explicit,default:0,tag:0"`,
    export serial_number: RawValue,
    export signature_algorithm: AlgorithmIdentifier,
    export issuer: RDNSequence,
    export validity: Validity,
    export subject: RDNSequence,
    export public_key: PublicKeyInfo,
}

export struct AlgorithmIdentifier {
    export algorithm: ObjectIdentifier,
}

export type RDNSequence = [RelativeDistinguishedNameSET]

export type RelativeDistinguishedNameSET = [AttributeTypeAndValue]

export struct AttributeTypeAndValue {
    export type: ObjectIdentifier,
    export value: any,
}

export struct Validity {
    export not_before: time::Time,
    export not_after: time::Time,
}

export struct PublicKeyInfo {
    export algorithm: AlgorithmIdentifier,
    export public_key: BitString,
}

export function test_certificate(mutable t: &testing::T) {
    let mutable cert = Certificate {}
    {
        let (_, err) = unmarshal(der_encoded_self_signed_cert_bytes, &cert)
        if err != nil {
            t.errorf("Unmarshal failed: %v", err)
        }
    }
    if not reflect::deep_equal(cert, der_encoded_self_signed_cert) {
        t.errorf("Bad result:\ngot: %+v\nwant: %+v", cert, der_encoded_self_signed_cert)
    }
}

export function test_certificate_with_nul(mutable t: &testing::T) {
    let mutable cert = Certificate {}
    {
        let (_, err) = unmarshal(der_encoded_paypal_nul_cert_bytes, &cert)
        if err == nil {
            t.error("Unmarshal succeeded, should not have")
        }
    }
}

struct RawStructTest {
    export raw: RawContent,
    export a: integer,
}

export function test_raw_structs(mutable t: &testing::T) {
    let mutable s = RawStructTest {}
    let input: [byte] = [0x30, 0x03, 0x02, 0x01, 0x50]
    let (rest, err) = unmarshal(input, &s)
    if rest.length() != 0 {
        t.errorf("incomplete parse: %x", rest)
        return
    }
    if err != nil {
        t.error(err)
        return
    }
    if s.a != 0x50 {
        t.errorf("bad value for A: got %d want %d", s.a, 0x50)
    }
    if not bytes::equal(s.raw as [byte], input) {
        t.errorf("bad value for Raw: got %x want %x", s.raw, input)
    }
}

struct OiEqualTest {
    first: ObjectIdentifier,
    second: ObjectIdentifier,
    same: boolean,
}

let oi_equal_tests: [OiEqualTest] = [OiEqualTest { first: ObjectIdentifier { 1, 2, 3 }, second: ObjectIdentifier { 1, 2, 3 }, same: true }, OiEqualTest { first: ObjectIdentifier { 1 }, second: ObjectIdentifier { 1, 2, 3 }, same: false }, OiEqualTest { first: ObjectIdentifier { 1, 2, 3 }, second: ObjectIdentifier { 10, 11, 12 }, same: false }]

export function test_object_identifier_equal(mutable t: &testing::T) {
    for o in oi_equal_tests {
        {
            let s = o.first.equal(o.second)
            if s != o.same {
                t.errorf("ObjectIdentifier.Equal: got: %t want: %t", s, o.same)
            }
        }
    }
}

let der_encoded_self_signed_cert = Certificate { tbs_certificate: TBSCertificate {
    version: 0,
    serial_number: RawValue {
        class: 0,
        tag: 2,
        is_compound: false,
        bytes: [0x0, 0x8c, 0xc3, 0x37, 0x92, 0x10, 0xec, 0x2c, 0x98],
        full_bytes: [2, 9, 0x0, 0x8c, 0xc3, 0x37, 0x92, 0x10, 0xec, 0x2c, 0x98],
    },
    signature_algorithm: AlgorithmIdentifier { algorithm: ObjectIdentifier { 1, 2, 840, 113549, 1, 1, 5 } },
    issuer: RDNSequence { RelativeDistinguishedNameSET { AttributeTypeAndValue { type: ObjectIdentifier { 2, 5, 4, 6 }, value: "XX" } }, RelativeDistinguishedNameSET { AttributeTypeAndValue { type: ObjectIdentifier { 2, 5, 4, 8 }, value: "Some-State" } }, RelativeDistinguishedNameSET { AttributeTypeAndValue { type: ObjectIdentifier { 2, 5, 4, 7 }, value: "City" } }, RelativeDistinguishedNameSET { AttributeTypeAndValue { type: ObjectIdentifier { 2, 5, 4, 10 }, value: "Internet Widgits Pty Ltd" } }, RelativeDistinguishedNameSET { AttributeTypeAndValue { type: ObjectIdentifier { 2, 5, 4, 3 }, value: "false.example.com" } }, RelativeDistinguishedNameSET { AttributeTypeAndValue { type: ObjectIdentifier { 1, 2, 840, 113549, 1, 9, 1 }, value: "false@example.com" } } },
    validity: Validity { not_before: time::date(2009, 10, 8, 0o0, 25, 53, 0, time::utc), not_after: time::date(2010, 10, 8, 0o0, 25, 53, 0, time::utc) },
    subject: RDNSequence { RelativeDistinguishedNameSET { AttributeTypeAndValue { type: ObjectIdentifier { 2, 5, 4, 6 }, value: "XX" } }, RelativeDistinguishedNameSET { AttributeTypeAndValue { type: ObjectIdentifier { 2, 5, 4, 8 }, value: "Some-State" } }, RelativeDistinguishedNameSET { AttributeTypeAndValue { type: ObjectIdentifier { 2, 5, 4, 7 }, value: "City" } }, RelativeDistinguishedNameSET { AttributeTypeAndValue { type: ObjectIdentifier { 2, 5, 4, 10 }, value: "Internet Widgits Pty Ltd" } }, RelativeDistinguishedNameSET { AttributeTypeAndValue { type: ObjectIdentifier { 2, 5, 4, 3 }, value: "false.example.com" } }, RelativeDistinguishedNameSET { AttributeTypeAndValue { type: ObjectIdentifier { 1, 2, 840, 113549, 1, 9, 1 }, value: "false@example.com" } } },
    public_key: PublicKeyInfo { algorithm: AlgorithmIdentifier { algorithm: ObjectIdentifier { 1, 2, 840, 113549, 1, 1, 1 } }, public_key: BitString { bytes: [
        0x30, 0x48, 0x2, 0x41, 0x0, 0xcd, 0xb7, 0x63, 0x9c, 0x32, 0x78, 0xf0, 0x6, 0xaa, 0x27,
        0x7f, 0x6e, 0xaf, 0x42, 0x90, 0x2b, 0x59, 0x2d, 0x8c, 0xbc, 0xbe, 0x38, 0xa1, 0xc9, 0x2b,
        0xa4, 0x69, 0x5a, 0x33, 0x1b, 0x1d, 0xea, 0xde, 0xad, 0xd8, 0xe9, 0xa5, 0xc2, 0x7e, 0x8c,
        0x4c, 0x2f, 0xd0, 0xa8, 0x88, 0x96, 0x57, 0x72, 0x2a, 0x4f, 0x2a, 0xf7, 0x58, 0x9c, 0xf2,
        0xc7, 0x70, 0x45, 0xdc, 0x8f, 0xde, 0xec, 0x35, 0x7d, 0x2, 0x3, 0x1, 0x0, 0x1
    ], bit_length: 592 } },
}, signature_algorithm: AlgorithmIdentifier { algorithm: ObjectIdentifier { 1, 2, 840, 113549, 1, 1, 5 } }, signature_value: BitString { bytes: [
    0xa6, 0x7b, 0x6, 0xec, 0x5e, 0xce, 0x92, 0x77, 0x2c, 0xa4, 0x13, 0xcb, 0xa3, 0xca, 0x12,
    0x56, 0x8f, 0xdc, 0x6c, 0x7b, 0x45, 0x11, 0xcd, 0x40, 0xa7, 0xf6, 0x59, 0x98, 0x4, 0x2,
    0xdf, 0x2b, 0x99, 0x8b, 0xb9, 0xa4, 0xa8, 0xcb, 0xeb, 0x34, 0xc0, 0xf0, 0xa7, 0x8c, 0xf8,
    0xd9, 0x1e, 0xde, 0x14, 0xa5, 0xed, 0x76, 0xbf, 0x11, 0x6f, 0xe3, 0x60, 0xaa, 0xfa, 0x88,
    0x21, 0x49, 0x4, 0x35
], bit_length: 512 } }

let der_encoded_self_signed_cert_bytes: [byte] = [
    0x30, 0x82, 0x02, 0x18, 0x30, 0x82, 0x01, 0xc2, 0x02, 0x09, 0x00, 0x8c, 0xc3, 0x37, 0x92,
    0x10, 0xec, 0x2c, 0x98, 0x30, 0x0d, 0x06, 0x09, 0x2a, 0x86, 0x48, 0x86, 0xf7, 0x0d, 0x01,
    0x01, 0x05, 0x05, 0x00, 0x30, 0x81, 0x92, 0x31, 0x0b, 0x30, 0x09, 0x06, 0x03, 0x55, 0x04,
    0x06, 0x13, 0x02, 0x58, 0x58, 0x31, 0x13, 0x30, 0x11, 0x06, 0x03, 0x55, 0x04, 0x08, 0x13,
    0x0a, 0x53, 0x6f, 0x6d, 0x65, 0x2d, 0x53, 0x74, 0x61, 0x74, 0x65, 0x31, 0x0d, 0x30, 0x0b,
    0x06, 0x03, 0x55, 0x04, 0x07, 0x13, 0x04, 0x43, 0x69, 0x74, 0x79, 0x31, 0x21, 0x30, 0x1f,
    0x06, 0x03, 0x55, 0x04, 0x0a, 0x13, 0x18, 0x49, 0x6e, 0x74, 0x65, 0x72, 0x6e, 0x65, 0x74,
    0x20, 0x57, 0x69, 0x64, 0x67, 0x69, 0x74, 0x73, 0x20, 0x50, 0x74, 0x79, 0x20, 0x4c, 0x74,
    0x64, 0x31, 0x1a, 0x30, 0x18, 0x06, 0x03, 0x55, 0x04, 0x03, 0x13, 0x11, 0x66, 0x61, 0x6c,
    0x73, 0x65, 0x2e, 0x65, 0x78, 0x61, 0x6d, 0x70, 0x6c, 0x65, 0x2e, 0x63, 0x6f, 0x6d, 0x31,
    0x20, 0x30, 0x1e, 0x06, 0x09, 0x2a, 0x86, 0x48, 0x86, 0xf7, 0x0d, 0x01, 0x09, 0x01, 0x16,
    0x11, 0x66, 0x61, 0x6c, 0x73, 0x65, 0x40, 0x65, 0x78, 0x61, 0x6d, 0x70, 0x6c, 0x65, 0x2e,
    0x63, 0x6f, 0x6d, 0x30, 0x1e, 0x17, 0x0d, 0x30, 0x39, 0x31, 0x30, 0x30, 0x38, 0x30, 0x30,
    0x32, 0x35, 0x35, 0x33, 0x5a, 0x17, 0x0d, 0x31, 0x30, 0x31, 0x30, 0x30, 0x38, 0x30, 0x30,
    0x32, 0x35, 0x35, 0x33, 0x5a, 0x30, 0x81, 0x92, 0x31, 0x0b, 0x30, 0x09, 0x06, 0x03, 0x55,
    0x04, 0x06, 0x13, 0x02, 0x58, 0x58, 0x31, 0x13, 0x30, 0x11, 0x06, 0x03, 0x55, 0x04, 0x08,
    0x13, 0x0a, 0x53, 0x6f, 0x6d, 0x65, 0x2d, 0x53, 0x74, 0x61, 0x74, 0x65, 0x31, 0x0d, 0x30,
    0x0b, 0x06, 0x03, 0x55, 0x04, 0x07, 0x13, 0x04, 0x43, 0x69, 0x74, 0x79, 0x31, 0x21, 0x30,
    0x1f, 0x06, 0x03, 0x55, 0x04, 0x0a, 0x13, 0x18, 0x49, 0x6e, 0x74, 0x65, 0x72, 0x6e, 0x65,
    0x74, 0x20, 0x57, 0x69, 0x64, 0x67, 0x69, 0x74, 0x73, 0x20, 0x50, 0x74, 0x79, 0x20, 0x4c,
    0x74, 0x64, 0x31, 0x1a, 0x30, 0x18, 0x06, 0x03, 0x55, 0x04, 0x03, 0x13, 0x11, 0x66, 0x61,
    0x6c, 0x73, 0x65, 0x2e, 0x65, 0x78, 0x61, 0x6d, 0x70, 0x6c, 0x65, 0x2e, 0x63, 0x6f, 0x6d,
    0x31, 0x20, 0x30, 0x1e, 0x06, 0x09, 0x2a, 0x86, 0x48, 0x86, 0xf7, 0x0d, 0x01, 0x09, 0x01,
    0x16, 0x11, 0x66, 0x61, 0x6c, 0x73, 0x65, 0x40, 0x65, 0x78, 0x61, 0x6d, 0x70, 0x6c, 0x65,
    0x2e, 0x63, 0x6f, 0x6d, 0x30, 0x5c, 0x30, 0x0d, 0x06, 0x09, 0x2a, 0x86, 0x48, 0x86, 0xf7,
    0x0d, 0x01, 0x01, 0x01, 0x05, 0x00, 0x03, 0x4b, 0x00, 0x30, 0x48, 0x02, 0x41, 0x00, 0xcd,
    0xb7, 0x63, 0x9c, 0x32, 0x78, 0xf0, 0x06, 0xaa, 0x27, 0x7f, 0x6e, 0xaf, 0x42, 0x90, 0x2b,
    0x59, 0x2d, 0x8c, 0xbc, 0xbe, 0x38, 0xa1, 0xc9, 0x2b, 0xa4, 0x69, 0x5a, 0x33, 0x1b, 0x1d,
    0xea, 0xde, 0xad, 0xd8, 0xe9, 0xa5, 0xc2, 0x7e, 0x8c, 0x4c, 0x2f, 0xd0, 0xa8, 0x88, 0x96,
    0x57, 0x72, 0x2a, 0x4f, 0x2a, 0xf7, 0x58, 0x9c, 0xf2, 0xc7, 0x70, 0x45, 0xdc, 0x8f, 0xde,
    0xec, 0x35, 0x7d, 0x02, 0x03, 0x01, 0x00, 0x01, 0x30, 0x0d, 0x06, 0x09, 0x2a, 0x86, 0x48,
    0x86, 0xf7, 0x0d, 0x01, 0x01, 0x05, 0x05, 0x00, 0x03, 0x41, 0x00, 0xa6, 0x7b, 0x06, 0xec,
    0x5e, 0xce, 0x92, 0x77, 0x2c, 0xa4, 0x13, 0xcb, 0xa3, 0xca, 0x12, 0x56, 0x8f, 0xdc, 0x6c,
    0x7b, 0x45, 0x11, 0xcd, 0x40, 0xa7, 0xf6, 0x59, 0x98, 0x04, 0x02, 0xdf, 0x2b, 0x99, 0x8b,
    0xb9, 0xa4, 0xa8, 0xcb, 0xeb, 0x34, 0xc0, 0xf0, 0xa7, 0x8c, 0xf8, 0xd9, 0x1e, 0xde, 0x14,
    0xa5, 0xed, 0x76, 0xbf, 0x11, 0x6f, 0xe3, 0x60, 0xaa, 0xfa, 0x88, 0x21, 0x49, 0x04, 0x35
]

let der_encoded_paypal_nul_cert_bytes: [byte] = [
    0x30, 0x82, 0x06, 0x44, 0x30, 0x82, 0x05, 0xad, 0xa0, 0x03, 0x02, 0x01, 0x02, 0x02, 0x03,
    0x00, 0xf0, 0x9b, 0x30, 0x0d, 0x06, 0x09, 0x2a, 0x86, 0x48, 0x86, 0xf7, 0x0d, 0x01, 0x01,
    0x05, 0x05, 0x00, 0x30, 0x82, 0x01, 0x12, 0x31, 0x0b, 0x30, 0x09, 0x06, 0x03, 0x55, 0x04,
    0x06, 0x13, 0x02, 0x45, 0x53, 0x31, 0x12, 0x30, 0x10, 0x06, 0x03, 0x55, 0x04, 0x08, 0x13,
    0x09, 0x42, 0x61, 0x72, 0x63, 0x65, 0x6c, 0x6f, 0x6e, 0x61, 0x31, 0x12, 0x30, 0x10, 0x06,
    0x03, 0x55, 0x04, 0x07, 0x13, 0x09, 0x42, 0x61, 0x72, 0x63, 0x65, 0x6c, 0x6f, 0x6e, 0x61,
    0x31, 0x29, 0x30, 0x27, 0x06, 0x03, 0x55, 0x04, 0x0a, 0x13, 0x20, 0x49, 0x50, 0x53, 0x20,
    0x43, 0x65, 0x72, 0x74, 0x69, 0x66, 0x69, 0x63, 0x61, 0x74, 0x69, 0x6f, 0x6e, 0x20, 0x41,
    0x75, 0x74, 0x68, 0x6f, 0x72, 0x69, 0x74, 0x79, 0x20, 0x73, 0x2e, 0x6c, 0x2e, 0x31, 0x2e,
    0x30, 0x2c, 0x06, 0x03, 0x55, 0x04, 0x0a, 0x14, 0x25, 0x67, 0x65, 0x6e, 0x65, 0x72, 0x61,
    0x6c, 0x40, 0x69, 0x70, 0x73, 0x63, 0x61, 0x2e, 0x63, 0x6f, 0x6d, 0x20, 0x43, 0x2e, 0x49,
    0x2e, 0x46, 0x2e, 0x20, 0x20, 0x42, 0x2d, 0x42, 0x36, 0x32, 0x32, 0x31, 0x30, 0x36, 0x39,
    0x35, 0x31, 0x2e, 0x30, 0x2c, 0x06, 0x03, 0x55, 0x04, 0x0b, 0x13, 0x25, 0x69, 0x70, 0x73,
    0x43, 0x41, 0x20, 0x43, 0x4c, 0x41, 0x53, 0x45, 0x41, 0x31, 0x20, 0x43, 0x65, 0x72, 0x74,
    0x69, 0x66, 0x69, 0x63, 0x61, 0x74, 0x69, 0x6f, 0x6e, 0x20, 0x41, 0x75, 0x74, 0x68, 0x6f,
    0x72, 0x69, 0x74, 0x79, 0x31, 0x2e, 0x30, 0x2c, 0x06, 0x03, 0x55, 0x04, 0x03, 0x13, 0x25,
    0x69, 0x70, 0x73, 0x43, 0x41, 0x20, 0x43, 0x4c, 0x41, 0x53, 0x45, 0x41, 0x31, 0x20, 0x43,
    0x65, 0x72, 0x74, 0x69, 0x66, 0x69, 0x63, 0x61, 0x74, 0x69, 0x6f, 0x6e, 0x20, 0x41, 0x75,
    0x74, 0x68, 0x6f, 0x72, 0x69, 0x74, 0x79, 0x31, 0x20, 0x30, 0x1e, 0x06, 0x09, 0x2a, 0x86,
    0x48, 0x86, 0xf7, 0x0d, 0x01, 0x09, 0x01, 0x16, 0x11, 0x67, 0x65, 0x6e, 0x65, 0x72, 0x61,
    0x6c, 0x40, 0x69, 0x70, 0x73, 0x63, 0x61, 0x2e, 0x63, 0x6f, 0x6d, 0x30, 0x1e, 0x17, 0x0d,
    0x30, 0x39, 0x30, 0x32, 0x32, 0x34, 0x32, 0x33, 0x30, 0x34, 0x31, 0x37, 0x5a, 0x17, 0x0d,
    0x31, 0x31, 0x30, 0x32, 0x32, 0x34, 0x32, 0x33, 0x30, 0x34, 0x31, 0x37, 0x5a, 0x30, 0x81,
    0x94, 0x31, 0x0b, 0x30, 0x09, 0x06, 0x03, 0x55, 0x04, 0x06, 0x13, 0x02, 0x55, 0x53, 0x31,
    0x13, 0x30, 0x11, 0x06, 0x03, 0x55, 0x04, 0x08, 0x13, 0x0a, 0x43, 0x61, 0x6c, 0x69, 0x66,
    0x6f, 0x72, 0x6e, 0x69, 0x61, 0x31, 0x16, 0x30, 0x14, 0x06, 0x03, 0x55, 0x04, 0x07, 0x13,
    0x0d, 0x53, 0x61, 0x6e, 0x20, 0x46, 0x72, 0x61, 0x6e, 0x63, 0x69, 0x73, 0x63, 0x6f, 0x31,
    0x11, 0x30, 0x0f, 0x06, 0x03, 0x55, 0x04, 0x0a, 0x13, 0x08, 0x53, 0x65, 0x63, 0x75, 0x72,
    0x69, 0x74, 0x79, 0x31, 0x14, 0x30, 0x12, 0x06, 0x03, 0x55, 0x04, 0x0b, 0x13, 0x0b, 0x53,
    0x65, 0x63, 0x75, 0x72, 0x65, 0x20, 0x55, 0x6e, 0x69, 0x74, 0x31, 0x2f, 0x30, 0x2d, 0x06,
    0x03, 0x55, 0x04, 0x03, 0x13, 0x26, 0x77, 0x77, 0x77, 0x2e, 0x70, 0x61, 0x79, 0x70, 0x61,
    0x6c, 0x2e, 0x63, 0x6f, 0x6d, 0x00, 0x73, 0x73, 0x6c, 0x2e, 0x73, 0x65, 0x63, 0x75, 0x72,
    0x65, 0x63, 0x6f, 0x6e, 0x6e, 0x65, 0x63, 0x74, 0x69, 0x6f, 0x6e, 0x2e, 0x63, 0x63, 0x30,
    0x81, 0x9f, 0x30, 0x0d, 0x06, 0x09, 0x2a, 0x86, 0x48, 0x86, 0xf7, 0x0d, 0x01, 0x01, 0x01,
    0x05, 0x00, 0x03, 0x81, 0x8d, 0x00, 0x30, 0x81, 0x89, 0x02, 0x81, 0x81, 0x00, 0xd2, 0x69,
    0xfa, 0x6f, 0x3a, 0x00, 0xb4, 0x21, 0x1b, 0xc8, 0xb1, 0x02, 0xd7, 0x3f, 0x19, 0xb2, 0xc4,
    0x6d, 0xb4, 0x54, 0xf8, 0x8b, 0x8a, 0xcc, 0xdb, 0x72, 0xc2, 0x9e, 0x3c, 0x60, 0xb9, 0xc6,
    0x91, 0x3d, 0x82, 0xb7, 0x7d, 0x99, 0xff, 0xd1, 0x29, 0x84, 0xc1, 0x73, 0x53, 0x9c, 0x82,
    0xdd, 0xfc, 0x24, 0x8c, 0x77, 0xd5, 0x41, 0xf3, 0xe8, 0x1e, 0x42, 0xa1, 0xad, 0x2d, 0x9e,
    0xff, 0x5b, 0x10, 0x26, 0xce, 0x9d, 0x57, 0x17, 0x73, 0x16, 0x23, 0x38, 0xc8, 0xd6, 0xf1,
    0xba, 0xa3, 0x96, 0x5b, 0x16, 0x67, 0x4a, 0x4f, 0x73, 0x97, 0x3a, 0x4d, 0x14, 0xa4, 0xf4,
    0xe2, 0x3f, 0x8b, 0x05, 0x83, 0x42, 0xd1, 0xd0, 0xdc, 0x2f, 0x7a, 0xe5, 0xb6, 0x10, 0xb2,
    0x11, 0xc0, 0xdc, 0x21, 0x2a, 0x90, 0xff, 0xae, 0x97, 0x71, 0x5a, 0x49, 0x81, 0xac, 0x40,
    0xf3, 0x3b, 0xb8, 0x59, 0xb2, 0x4f, 0x02, 0x03, 0x01, 0x00, 0x01, 0xa3, 0x82, 0x03, 0x21,
    0x30, 0x82, 0x03, 0x1d, 0x30, 0x09, 0x06, 0x03, 0x55, 0x1d, 0x13, 0x04, 0x02, 0x30, 0x00,
    0x30, 0x11, 0x06, 0x09, 0x60, 0x86, 0x48, 0x01, 0x86, 0xf8, 0x42, 0x01, 0x01, 0x04, 0x04,
    0x03, 0x02, 0x06, 0x40, 0x30, 0x0b, 0x06, 0x03, 0x55, 0x1d, 0x0f, 0x04, 0x04, 0x03, 0x02,
    0x03, 0xf8, 0x30, 0x13, 0x06, 0x03, 0x55, 0x1d, 0x25, 0x04, 0x0c, 0x30, 0x0a, 0x06, 0x08,
    0x2b, 0x06, 0x01, 0x05, 0x05, 0x07, 0x03, 0x01, 0x30, 0x1d, 0x06, 0x03, 0x55, 0x1d, 0x0e,
    0x04, 0x16, 0x04, 0x14, 0x61, 0x8f, 0x61, 0x34, 0x43, 0x55, 0x14, 0x7f, 0x27, 0x09, 0xce,
    0x4c, 0x8b, 0xea, 0x9b, 0x7b, 0x19, 0x25, 0xbc, 0x6e, 0x30, 0x1f, 0x06, 0x03, 0x55, 0x1d,
    0x23, 0x04, 0x18, 0x30, 0x16, 0x80, 0x14, 0x0e, 0x07, 0x60, 0xd4, 0x39, 0xc9, 0x1b, 0x5b,
    0x5d, 0x90, 0x7b, 0x23, 0xc8, 0xd2, 0x34, 0x9d, 0x4a, 0x9a, 0x46, 0x39, 0x30, 0x09, 0x06,
    0x03, 0x55, 0x1d, 0x11, 0x04, 0x02, 0x30, 0x00, 0x30, 0x1c, 0x06, 0x03, 0x55, 0x1d, 0x12,
    0x04, 0x15, 0x30, 0x13, 0x81, 0x11, 0x67, 0x65, 0x6e, 0x65, 0x72, 0x61, 0x6c, 0x40, 0x69,
    0x70, 0x73, 0x63, 0x61, 0x2e, 0x63, 0x6f, 0x6d, 0x30, 0x72, 0x06, 0x09, 0x60, 0x86, 0x48,
    0x01, 0x86, 0xf8, 0x42, 0x01, 0x0d, 0x04, 0x65, 0x16, 0x63, 0x4f, 0x72, 0x67, 0x61, 0x6e,
    0x69, 0x7a, 0x61, 0x74, 0x69, 0x6f, 0x6e, 0x20, 0x49, 0x6e, 0x66, 0x6f, 0x72, 0x6d, 0x61,
    0x74, 0x69, 0x6f, 0x6e, 0x20, 0x4e, 0x4f, 0x54, 0x20, 0x56, 0x41, 0x4c, 0x49, 0x44, 0x41,
    0x54, 0x45, 0x44, 0x2e, 0x20, 0x43, 0x4c, 0x41, 0x53, 0x45, 0x41, 0x31, 0x20, 0x53, 0x65,
    0x72, 0x76, 0x65, 0x72, 0x20, 0x43, 0x65, 0x72, 0x74, 0x69, 0x66, 0x69, 0x63, 0x61, 0x74,
    0x65, 0x20, 0x69, 0x73, 0x73, 0x75, 0x65, 0x64, 0x20, 0x62, 0x79, 0x20, 0x68, 0x74, 0x74,
    0x70, 0x73, 0x3a, 0x2f, 0x2f, 0x77, 0x77, 0x77, 0x2e, 0x69, 0x70, 0x73, 0x63, 0x61, 0x2e,
    0x63, 0x6f, 0x6d, 0x2f, 0x30, 0x2f, 0x06, 0x09, 0x60, 0x86, 0x48, 0x01, 0x86, 0xf8, 0x42,
    0x01, 0x02, 0x04, 0x22, 0x16, 0x20, 0x68, 0x74, 0x74, 0x70, 0x73, 0x3a, 0x2f, 0x2f, 0x77,
    0x77, 0x77, 0x2e, 0x69, 0x70, 0x73, 0x63, 0x61, 0x2e, 0x63, 0x6f, 0x6d, 0x2f, 0x69, 0x70,
    0x73, 0x63, 0x61, 0x32, 0x30, 0x30, 0x32, 0x2f, 0x30, 0x43, 0x06, 0x09, 0x60, 0x86, 0x48,
    0x01, 0x86, 0xf8, 0x42, 0x01, 0x04, 0x04, 0x36, 0x16, 0x34, 0x68, 0x74, 0x74, 0x70, 0x73,
    0x3a, 0x2f, 0x2f, 0x77, 0x77, 0x77, 0x2e, 0x69, 0x70, 0x73, 0x63, 0x61, 0x2e, 0x63, 0x6f,
    0x6d, 0x2f, 0x69, 0x70, 0x73, 0x63, 0x61, 0x32, 0x30, 0x30, 0x32, 0x2f, 0x69, 0x70, 0x73,
    0x63, 0x61, 0x32, 0x30, 0x30, 0x32, 0x43, 0x4c, 0x41, 0x53, 0x45, 0x41, 0x31, 0x2e, 0x63,
    0x72, 0x6c, 0x30, 0x46, 0x06, 0x09, 0x60, 0x86, 0x48, 0x01, 0x86, 0xf8, 0x42, 0x01, 0x03,
    0x04, 0x39, 0x16, 0x37, 0x68, 0x74, 0x74, 0x70, 0x73, 0x3a, 0x2f, 0x2f, 0x77, 0x77, 0x77,
    0x2e, 0x69, 0x70, 0x73, 0x63, 0x61, 0x2e, 0x63, 0x6f, 0x6d, 0x2f, 0x69, 0x70, 0x73, 0x63,
    0x61, 0x32, 0x30, 0x30, 0x32, 0x2f, 0x72, 0x65, 0x76, 0x6f, 0x63, 0x61, 0x74, 0x69, 0x6f,
    0x6e, 0x43, 0x4c, 0x41, 0x53, 0x45, 0x41, 0x31, 0x2e, 0x68, 0x74, 0x6d, 0x6c, 0x3f, 0x30,
    0x43, 0x06, 0x09, 0x60, 0x86, 0x48, 0x01, 0x86, 0xf8, 0x42, 0x01, 0x07, 0x04, 0x36, 0x16,
    0x34, 0x68, 0x74, 0x74, 0x70, 0x73, 0x3a, 0x2f, 0x2f, 0x77, 0x77, 0x77, 0x2e, 0x69, 0x70,
    0x73, 0x63, 0x61, 0x2e, 0x63, 0x6f, 0x6d, 0x2f, 0x69, 0x70, 0x73, 0x63, 0x61, 0x32, 0x30,
    0x30, 0x32, 0x2f, 0x72, 0x65, 0x6e, 0x65, 0x77, 0x61, 0x6c, 0x43, 0x4c, 0x41, 0x53, 0x45,
    0x41, 0x31, 0x2e, 0x68, 0x74, 0x6d, 0x6c, 0x3f, 0x30, 0x41, 0x06, 0x09, 0x60, 0x86, 0x48,
    0x01, 0x86, 0xf8, 0x42, 0x01, 0x08, 0x04, 0x34, 0x16, 0x32, 0x68, 0x74, 0x74, 0x70, 0x73,
    0x3a, 0x2f, 0x2f, 0x77, 0x77, 0x77, 0x2e, 0x69, 0x70, 0x73, 0x63, 0x61, 0x2e, 0x63, 0x6f,
    0x6d, 0x2f, 0x69, 0x70, 0x73, 0x63, 0x61, 0x32, 0x30, 0x30, 0x32, 0x2f, 0x70, 0x6f, 0x6c,
    0x69, 0x63, 0x79, 0x43, 0x4c, 0x41, 0x53, 0x45, 0x41, 0x31, 0x2e, 0x68, 0x74, 0x6d, 0x6c,
    0x30, 0x81, 0x83, 0x06, 0x03, 0x55, 0x1d, 0x1f, 0x04, 0x7c, 0x30, 0x7a, 0x30, 0x39, 0xa0,
    0x37, 0xa0, 0x35, 0x86, 0x33, 0x68, 0x74, 0x74, 0x70, 0x3a, 0x2f, 0x2f, 0x77, 0x77, 0x77,
    0x2e, 0x69, 0x70, 0x73, 0x63, 0x61, 0x2e, 0x63, 0x6f, 0x6d, 0x2f, 0x69, 0x70, 0x73, 0x63,
    0x61, 0x32, 0x30, 0x30, 0x32, 0x2f, 0x69, 0x70, 0x73, 0x63, 0x61, 0x32, 0x30, 0x30, 0x32,
    0x43, 0x4c, 0x41, 0x53, 0x45, 0x41, 0x31, 0x2e, 0x63, 0x72, 0x6c, 0x30, 0x3d, 0xa0, 0x3b,
    0xa0, 0x39, 0x86, 0x37, 0x68, 0x74, 0x74, 0x70, 0x3a, 0x2f, 0x2f, 0x77, 0x77, 0x77, 0x62,
    0x61, 0x63, 0x6b, 0x2e, 0x69, 0x70, 0x73, 0x63, 0x61, 0x2e, 0x63, 0x6f, 0x6d, 0x2f, 0x69,
    0x70, 0x73, 0x63, 0x61, 0x32, 0x30, 0x30, 0x32, 0x2f, 0x69, 0x70, 0x73, 0x63, 0x61, 0x32,
    0x30, 0x30, 0x32, 0x43, 0x4c, 0x41, 0x53, 0x45, 0x41, 0x31, 0x2e, 0x63, 0x72, 0x6c, 0x30,
    0x32, 0x06, 0x08, 0x2b, 0x06, 0x01, 0x05, 0x05, 0x07, 0x01, 0x01, 0x04, 0x26, 0x30, 0x24,
    0x30, 0x22, 0x06, 0x08, 0x2b, 0x06, 0x01, 0x05, 0x05, 0x07, 0x30, 0x01, 0x86, 0x16, 0x68,
    0x74, 0x74, 0x70, 0x3a, 0x2f, 0x2f, 0x6f, 0x63, 0x73, 0x70, 0x2e, 0x69, 0x70, 0x73, 0x63,
    0x61, 0x2e, 0x63, 0x6f, 0x6d, 0x2f, 0x30, 0x0d, 0x06, 0x09, 0x2a, 0x86, 0x48, 0x86, 0xf7,
    0x0d, 0x01, 0x01, 0x05, 0x05, 0x00, 0x03, 0x81, 0x81, 0x00, 0x68, 0xee, 0x79, 0x97, 0x97,
    0xdd, 0x3b, 0xef, 0x16, 0x6a, 0x06, 0xf2, 0x14, 0x9a, 0x6e, 0xcd, 0x9e, 0x12, 0xf7, 0xaa,
    0x83, 0x10, 0xbd, 0xd1, 0x7c, 0x98, 0xfa, 0xc7, 0xae, 0xd4, 0x0e, 0x2c, 0x9e, 0x38, 0x05,
    0x9d, 0x52, 0x60, 0xa9, 0x99, 0x0a, 0x81, 0xb4, 0x98, 0x90, 0x1d, 0xae, 0xbb, 0x4a, 0xd7,
    0xb9, 0xdc, 0x88, 0x9e, 0x37, 0x78, 0x41, 0x5b, 0xf7, 0x82, 0xa5, 0xf2, 0xba, 0x41, 0x25,
    0x5a, 0x90, 0x1a, 0x1e, 0x45, 0x38, 0xa1, 0x52, 0x58, 0x75, 0x94, 0x26, 0x44, 0xfb, 0x20,
    0x07, 0xba, 0x44, 0xcc, 0xe5, 0x4a, 0x2d, 0x72, 0x3f, 0x98, 0x47, 0xf6, 0x26, 0xdc, 0x05,
    0x46, 0x05, 0x07, 0x63, 0x21, 0xab, 0x46, 0x9b, 0x9c, 0x78, 0xd5, 0x54, 0x5b, 0x3d, 0x0c,
    0x1e, 0xc8, 0x64, 0x8c, 0xb5, 0x50, 0x23, 0x82, 0x6f, 0xdb, 0xb8, 0x22, 0x1c, 0x43, 0x96,
    0x07, 0xa8, 0xbb
]

let string_slice_test_data: [[string]] = [["foo", "bar"], ["foo", "\\bar"], ["foo", "\"bar\""], ["foo", "åäö"]]

export function test_string_slice(mutable t: &testing::T) {
    for test in string_slice_test_data {
        let (bs, mutable err) = marshal(test)
        if err != nil {
            t.error(err)
        }
        let mutable res: [string] = nil
        (_, err) = unmarshal(bs, &res)
        if err != nil {
            t.error(err)
        }
        if fmt::sprintf("%v", res) != fmt::sprintf("%v", test) {
            t.errorf("incorrect marshal/unmarshal; %v != %v", res, test)
        }
    }
}

struct ExplicitTaggedTimeTest {
    export time: time::Time `asn1:"explicit,tag:0"`,
}

let explicit_tagged_time_test_data: [struct { in: [byte], out: ExplicitTaggedTimeTest }] = [struct { in: [byte], out: ExplicitTaggedTimeTest } { in: [0x30, 0x11, 0xa0, 0xf, 0x17, 0xd, '9', '1', '0', '5', '0', '6', '1', '6', '4', '5', '4', '0', 'Z'], out: ExplicitTaggedTimeTest { time: time::date(1991, 0o5, 0o6, 16, 45, 40, 0, time::utc) } }, struct { in: [byte], out: ExplicitTaggedTimeTest } { in: [
    0x30, 0x17, 0xa0, 0xf, 0x18, 0x13, '2', '0', '1', '0', '0', '1', '0', '2', '0', '3', '0',
    '4', '0', '5', '+', '0', '6', '0', '7'
], out: ExplicitTaggedTimeTest { time: time::date(2010, 0o1, 0o2, 0o3, 0o4, 0o5, 0, time::fixed_zone("", 6 * 60 * 60 + 7 * 60)) } }]

export function test_explicit_tagged_time(mutable t: &testing::T) {
    for (i, test) in explicit_tagged_time_test_data {
        let mutable got = ExplicitTaggedTimeTest {}
        let (_, err) = unmarshal(test.in, &got)
        if err != nil {
            t.errorf("Unmarshal failed at index %d %v", i, err)
        }
        if not got.time.equal(test.out.time) {
            t.errorf("#%d: got %v, want %v", i, got.time, test.out.time)
        }
    }
}

struct ImplicitTaggedTimeTest {
    export time: time::Time `asn1:"tag:24"`,
}

export function test_implicit_tagged_time(mutable t: &testing::T) {
    let der: [byte] = [0x30, 0x0f, 0x80 | 24, 0xd, '9', '1', '0', '5', '0', '6', '1', '6', '4', '5', '4', '0', 'Z']
    let mutable result = ImplicitTaggedTimeTest {}
    {
        let (_, err) = unmarshal(der, &result)
        if err != nil {
            t.fatalf("Error while parsing: %s", err)
        }
    }
    {
        let expected = time::date(1991, 0o5, 0o6, 16, 45, 40, 0, time::utc)
        if not result.time.equal(expected) {
            t.errorf("Wrong result. Got %v, want %v", result.time, expected)
        }
    }
}

struct TruncatedExplicitTagTest {
    export test: integer `asn1:"explicit,tag:0"`,
}

export function test_truncated_explicit_tag(mutable t: &testing::T) {
    let der: [byte] = [0x30, 0x02, 0xa0, 0x30]
    let mutable result = TruncatedExplicitTagTest {}
    {
        let (_, err) = unmarshal(der, &result)
        if err == nil {
            t.error("Unmarshal returned without error")
        }
    }
}

struct InvalidUTF8Test {
    export str: string `asn1:"utf8"`,
}

export function test_unmarshal_invalid_utf8(mutable t: &testing::T) {
    let data = "0\x05\f\x03a\xc9c" as [byte]
    let mutable result = InvalidUTF8Test {}
    let (_, err) = unmarshal(data, &result)
    const EXPECTED_SUBSTRING = "UTF"
    if err == nil {
        t.fatal("Successfully unmarshaled invalid UTF-8 data")
    } else if not strings::contains(err.error(), EXPECTED_SUBSTRING) {
        t.fatalf("Expected error to mention %q but error was %q", EXPECTED_SUBSTRING, err.error())
    }
}

export function test_marshal_nil_value(mutable t: &testing::T) {
    let nil_value_test_data: [any] = [nil, struct { export v: any } {}]
    for (i, test) in nil_value_test_data {
        {
            let (_, err) = marshal(test)
            if err == nil {
                t.fatalf("#%d: successfully marshaled nil value", i)
            }
        }
    }
}

struct Unexported {
    export x: integer,
    y: integer,
}

struct Exported {
    export x: integer,
    export y: integer,
}

export function test_unexported_struct_field(mutable t: &testing::T) {
    let want = StructuralError { msg: "struct contains unexported fields" }
    let (_, mutable err) = marshal(Unexported { x: 5, y: 1 })
    if err != want {
        t.errorf("got %v, want %v", err, want)
    }
    let (bs, _re_0_1) = marshal(Exported { x: 5, y: 1 })
    err = _re_0_1
    if err != nil {
        t.fatal(err)
    }
    let mutable u = Unexported {}
    (_, err) = unmarshal(bs, &u)
    if err != want {
        t.errorf("got %v, want %v", err, want)
    }
}

export function test_null(mutable t: &testing::T) {
    let (marshaled, err) = marshal(null_raw_value)
    if err != nil {
        t.fatal(err)
    }
    if not bytes::equal(null_bytes, marshaled) {
        t.errorf("Expected Marshal of NullRawValue to yield %x, got %x", null_bytes, marshaled)
    }
    let mutable unmarshaled = RawValue {}
    {
        let (_, err) = unmarshal(null_bytes, &unmarshaled)
        if err != nil {
            t.fatal(err)
        }
    }
    unmarshaled.full_bytes = null_raw_value.full_bytes
    if unmarshaled.bytes.length() == 0 {
        unmarshaled.bytes = null_raw_value.bytes
    }
    if not reflect::deep_equal(null_raw_value, unmarshaled) {
        t.errorf("Expected Unmarshal of NullBytes to yield %v, got %v", null_raw_value, unmarshaled)
    }
}

export function test_explicit_tag_raw_value_struct(mutable t: &testing::T) {
    struct Foo {
        export a: RawValue `asn1:"optional,explicit,tag:5"`,
        export b: [byte] `asn1:"optional,explicit,tag:6"`,
    }
    let before = Foo { b: [1, 2, 3] }
    let (der_bytes, err) = marshal(before)
    if err != nil {
        t.fatal(err)
    }
    let mutable after = Foo {}
    {
        let (rest, err) = unmarshal(der_bytes, &after)
        if err != nil or rest.length() != 0 {
            t.fatal(err)
        }
    }
    let got = fmt::sprintf("%#v", after)
    let want = fmt::sprintf("%#v", before)
    if got != want {
        t.errorf("got %s, want %s (DER: %x)", got, want, der_bytes)
    }
}

export function test_tagged_raw_value(mutable t: &testing::T) {
    struct TaggedRawValue {
        export a: RawValue `asn1:"tag:5"`,
    }
    struct UntaggedRawValue {
        export a: RawValue,
    }
    const IS_COMPOUND = 0x20
    const TAG = 5
    let tests: [struct { should_match: boolean, der_bytes: [byte] }] = [
        struct { should_match: boolean, der_bytes: [byte] } { should_match: false, der_bytes: [0x30, 3, TAG_INTEGER, 1, 1] },
        struct { should_match: boolean, der_bytes: [byte] } { should_match: true, der_bytes: [0x30, 3, (CLASS_CONTEXT_SPECIFIC << 6) | TAG, 1, 1] },
        struct { should_match: boolean, der_bytes: [byte] } { should_match: true, der_bytes: [0x30, 3, (CLASS_CONTEXT_SPECIFIC << 6) | TAG | IS_COMPOUND, 1, 1] },
        struct { should_match: boolean, der_bytes: [byte] } { should_match: false, der_bytes: [0x30, 3, (CLASS_APPLICATION << 6) | TAG | IS_COMPOUND, 1, 1] },
        struct { should_match: boolean, der_bytes: [byte] } { should_match: false, der_bytes: [0x30, 3, (CLASS_PRIVATE << 6) | TAG | IS_COMPOUND, 1, 1] }
    ]
    for (i, test) in tests {
        let mutable tagged = TaggedRawValue {}
        {
            let (_, err) = unmarshal(test.der_bytes, &tagged)
            if (err == nil) != test.should_match {
                t.errorf("#%d: unexpected result parsing %x: %s", i, test.der_bytes, err)
            }
        }
        let mutable untagged = UntaggedRawValue {}
        {
            let (_, err) = unmarshal(test.der_bytes, &untagged)
            if err != nil {
                t.errorf("#%d: unexpected failure parsing %x with untagged RawValue: %s", i, test.der_bytes, err)
            }
        }
    }
}

let bmp_string_tests: [struct { name: string, decoded: string, encoded_hex: string, invalid: boolean }] = [struct { name: string, decoded: string, encoded_hex: string, invalid: boolean } {
    name: "empty string",
    decoded: "",
    encoded_hex: "0000",
    invalid: false,
}, struct { name: string, decoded: string, encoded_hex: string, invalid: boolean } {
    name: "rfc7292 example",
    decoded: "Beavis",
    encoded_hex: "0042006500610076006900730000",
    invalid: false,
}, struct { name: string, decoded: string, encoded_hex: string, invalid: boolean } {
    name: "letterlike symbols",
    decoded: "\u2115 - Double-struck N",
    encoded_hex: "21150020002d00200044006f00750062006c0065002d00730074007200750063006b0020004e0000",
    invalid: false,
}, struct { name: string, decoded: string, encoded_hex: string, invalid: boolean } {
    name: "invalid length",
    decoded: "",
    encoded_hex: "ff",
    invalid: true,
}, struct { name: string, decoded: string, encoded_hex: string, invalid: boolean } {
    name: "invalid surrogate",
    decoded: "",
    encoded_hex: "5051d801",
    invalid: true,
}, struct { name: string, decoded: string, encoded_hex: string, invalid: boolean } {
    name: "invalid noncharacter 0xfdd1",
    decoded: "",
    encoded_hex: "5051fdd1",
    invalid: true,
}, struct { name: string, decoded: string, encoded_hex: string, invalid: boolean } {
    name: "invalid noncharacter 0xffff",
    decoded: "",
    encoded_hex: "5051ffff",
    invalid: true,
}, struct { name: string, decoded: string, encoded_hex: string, invalid: boolean } {
    name: "invalid noncharacter 0xfffe",
    decoded: "",
    encoded_hex: "5051fffe",
    invalid: true,
}]

export function test_bmp_string(mutable t: &testing::T) {
    for test in bmp_string_tests {
        t.run(test.name, function(mutable t: &testing::T) {
            let (encoded, mutable err) = hex::decode_string(test.encoded_hex)
            if err != nil {
                t.fatalf("failed to decode from hex string: %s", err)
            }
            let (decoded, _re_1_1) = parse_bmp_string(encoded)
            err = _re_1_1
            if err != nil and not test.invalid {
                t.errorf("parseBMPString failed: %s", err)
            } else if test.invalid and err == nil {
                t.error("parseBMPString didn't fail as expected")
            }
            if decoded != test.decoded {
                t.errorf("parseBMPString(%q): got %q, want %q", encoded, decoded, test.decoded)
            }
        })
    }
}

export function test_non_minimal_encoded_oid(mutable t: &testing::T) {
    let (h, mutable err) = hex::decode_string("060a2a80864886f70d01010b")
    if err != nil {
        t.fatalf("failed to decode from hex string: %s", err)
    }
    let mutable oid: ObjectIdentifier = nil
    (_, err) = unmarshal(h, &oid)
    if err == nil {
        t.fatalf("accepted non-minimally encoded oid")
    }
}

export function benchmark_object_identifier_string(b: &testing::B) {
    let oid_public_key_rsa = ObjectIdentifier { 1, 2, 840, 113549, 1, 1, 1 }
    {
        let mutable i = 0
        while i < b.n {
            _ = oid_public_key_rsa.string()
            i += 1
        }
    }
}

export function test_implicit_type_roundtrip(mutable t: &testing::T) {
    struct Tagged {
        export ia5: string `asn1:"tag:1,ia5"`,
        export printable: string `asn1:"tag:2,printable"`,
        export utf8: string `asn1:"tag:3,utf8"`,
        export numeric: string `asn1:"tag:4,numeric"`,
        export utc: time::Time `asn1:"tag:5,utc"`,
        export generalized: time::Time `asn1:"tag:6,generalized"`,
    }
    let a = Tagged {
        ia5: "ia5",
        printable: "printable",
        utf8: "utf8",
        numeric: "123 456",
        utc: time::now().utc().truncate(time::SECOND),
        generalized: time::now().utc().truncate(time::SECOND),
    }
    let (enc, err) = marshal(a)
    if err != nil {
        t.fatalf("Marshal failed: %s", err)
    }
    let mutable b = Tagged {}
    {
        let (_, err) = unmarshal(enc, &b)
        if err != nil {
            t.fatalf("Unmarshal failed: %s", err)
        }
    }
    if not reflect::deep_equal(a, b) {
        t.fatalf("Unexpected diff after roundtripping struct\na: %#v\nb: %#v", a, b)
    }
}

export function test_parsing_memory_consumption(mutable t: &testing::T) {
    let mutable der_bomb = ([byte])::with_length(10_000_000)
    for i in 0..<der_bomb.length() {
        der_bomb[i] = 0x30
    }
    der_bomb = ([byte]) { 0x30, 0x83, 0x98, 0x96, 0x80 }.extend(der_bomb)
    let mutable m = runtime::MemStats {}
    runtime::gc()
    runtime::read_mem_stats(&m)
    let mem_before = m.total_alloc
    let mutable out: [struct { export id: [integer], export critical: boolean `asn1:"optional"`, export value: [byte] }] = nil
    let (_, err) = unmarshal(der_bomb, &out)
    if not errors::as(err, &SyntaxError {}) {
        t.fatalf("Incorrect error result: want (%v), but got (%v) instead", &SyntaxError {}, err)
    }
    runtime::read_mem_stats(&m)
    let mem_diff = m.total_alloc - mem_before
    if mem_diff > 10 << 21 {
        t.errorf("Too much memory allocated while parsing DER: %v MiB", mem_diff / 1024 / 1024)
    }
}

export function test_unmarshal_nesting_limit_slice(mutable t: &testing::T) {
    type Recursive = [Recursive]
    let mutable limit = 10000
    if runtime::GOARCH == "wasm" {
        limit = 5000
    }
    let make_data = function(mutable t: &testing::T, depth: integer) -> [byte] {
        let mutable r: Recursive = nil
        for _ in 0..<depth - 1 {
            r = Recursive { r }
        }
        let (data, err) = marshal(r)
        if err != nil {
            t.fatalf("Marshal failed: %v", err)
        }
        return data
    }
    t.run("below limit", function(mutable t: &testing::T) {
        let data = make_data(t, limit)
        let mutable r: Recursive = nil
        {
            let (_, err) = unmarshal(data, &r)
            if err != nil {
                t.errorf("Unmarshal failed at depth %d: %v", limit, err)
            }
        }
    })
    t.run("above limit", function(mutable t: &testing::T) {
        let data = make_data(t, limit + 1)
        let mutable r: Recursive = nil
        let (_, err) = unmarshal(data, &r)
        if err == nil {
            t.fatalf("Unmarshal succeeded at depth %d, want error", limit + 1)
        }
        {
            let got = err.error()
            let want = "asn1: structure error: nesting depth exceeded"
            if got != want {
                t.errorf("Unmarshal error mismatch\ngot:  %q\nwant: %q", got, want)
            }
        }
    })
}

// Note that recursive structs fail in half the normal limit because each level
// of nesting in a struct (with a slice field) involves two depth increments
// (one for the struct and one for the slice).
export function test_unmarshal_nesting_limit_struct(mutable t: &testing::T) {
    struct Recursive {
        export next: [Recursive] `asn1:"optional"`,
    }
    let mutable limit = 5000
    if runtime::GOARCH == "wasm" {
        limit = 2500
    }
    let make_data = function(mutable t: &testing::T, depth: integer) -> [byte] {
        let mutable r = Recursive {}
        for _ in 0..<depth - 1 {
            r = Recursive { next: [r] }
        }
        let (data, err) = marshal(r)
        if err != nil {
            t.fatalf("Marshal failed: %v", err)
        }
        return data
    }
    t.run("below limit", function(mutable t: &testing::T) {
        let data = make_data(t, limit)
        let mutable r = Recursive {}
        {
            let (_, err) = unmarshal(data, &r)
            if err != nil {
                t.errorf("Unmarshal failed at depth %d: %v", limit, err)
            }
        }
    })
    t.run("above limit", function(mutable t: &testing::T) {
        let data = make_data(t, limit + 1)
        let mutable r = Recursive {}
        let (_, err) = unmarshal(data, &r)
        if err == nil {
            t.fatalf("Unmarshal succeeded at depth %d, want error", limit + 1)
        }
        {
            let got = err.error()
            let want = "asn1: structure error: nesting depth exceeded"
            if got != want {
                t.errorf("Unmarshal error mismatch\ngot:  %q\nwant: %q", got, want)
            }
        }
    })
}

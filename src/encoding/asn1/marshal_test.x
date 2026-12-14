// Copyright 2009 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// Translated from go1.27.5 src/encoding/asn1/marshal_test.go
module asn1

import bytes
import encoding.hex
import math.big
import reflect
import slices
import strings
import testing
import time

struct IntStruct {
    export a: integer,
}

struct TwoIntStruct {
    export a: integer,
    export b: integer,
}

struct BigIntStruct {
    export a: &big::Int,
}

struct NestedStruct {
    export a: IntStruct,
}

struct RawContentsStruct {
    export raw: RawContent,
    export a: integer,
}

struct ImplicitTagTest {
    export a: integer,
}

struct ExplicitTagTest {
    export a: integer,
}

struct FlagTest {
    export a: Flag,
}

struct GeneralizedTimeTest {
    export a: time::Time,
}

struct Ia5StringTest {
    export a: string,
}

struct PrintableStringTest {
    export a: string,
}

struct GenericStringTest {
    export a: string,
}

struct OptionalRawValueTest {
    export a: RawValue,
}

struct OmitEmptyTest {
    export a: [string],
}

struct DefaultTest {
    export a: integer,
}

struct ApplicationTest {
    export a: integer,
    export b: integer,
}

struct PrivateTest {
    export a: integer,
    export b: integer,
    export c: integer,
    export d: integer,
}

struct NumericStringTest {
    export a: string,
}

type TestSET = [integer]

export let pst = time::fixed_zone("PST", -8 * 60 * 60)

struct MarshalTest {
    in: any,
    out: string,
}

function far_future() -> time::Time {
    let (t, err) = time::parse(time::RFC3339, "2100-04-05T12:01:01Z")
    if err != nil {
        panic(err)
    }
    return t
}

let marshal_tests: [MarshalTest] = [
    MarshalTest { in: 10, out: "02010a" }, MarshalTest { in: 127, out: "02017f" },
    MarshalTest { in: 128, out: "02020080" }, MarshalTest { in: -128, out: "020180" },
    MarshalTest { in: -129, out: "0202ff7f" },
    MarshalTest { in: IntStruct { a: 64 }, out: "3003020140" },
    MarshalTest { in: BigIntStruct { a: big::new_int(0x123456) }, out: "30050203123456" },
    MarshalTest { in: TwoIntStruct { a: 64, b: 65 }, out: "3006020140020141" },
    MarshalTest { in: NestedStruct { a: IntStruct { a: 127 } }, out: "3005300302017f" },
    MarshalTest { in: [1, 2, 3], out: "0403010203" },
    MarshalTest { in: ImplicitTagTest { a: 64 }, out: "3003850140" },
    MarshalTest { in: ExplicitTagTest { a: 64 }, out: "3005a503020140" },
    MarshalTest { in: FlagTest { a: true }, out: "30028000" },
    MarshalTest { in: FlagTest { a: false }, out: "3000" },
    MarshalTest { in: time::unix(0, 0).utc(), out: "170d3730303130313030303030305a" },
    MarshalTest { in: time::unix(1258325776, 0).utc(), out: "170d3039313131353232353631365a" },
    MarshalTest { in: time::unix(1258325776, 0).in(pst), out: "17113039313131353134353631362d30383030" },
    MarshalTest { in: far_future(), out: "180f32313030303430353132303130315a" },
    MarshalTest { in: GeneralizedTimeTest { a: time::unix(1258325776, 0).utc() }, out: "3011180f32303039313131353232353631365a" },
    MarshalTest { in: BitString { bytes: [0x80], bit_length: 1 }, out: "03020780" },
    MarshalTest { in: BitString { bytes: [0x81, 0xf0], bit_length: 12 }, out: "03030481f0" },
    MarshalTest { in: [1, 2, 3, 4] as ObjectIdentifier, out: "06032a0304" },
    MarshalTest { in: [1, 2, 840, 133549, 1, 1, 5] as ObjectIdentifier, out: "06092a864888932d010105" },
    MarshalTest { in: [2, 100, 3] as ObjectIdentifier, out: "0603813403" },
    MarshalTest { in: "test", out: "130474657374" },
    MarshalTest { in: "" + "xxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxx" + "xxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxx" + "xxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxx" + "xxxxxxxxxxxxxxxxxxxxxxxxxxxxxxx", out: "137f" + "7878787878787878787878787878787878787878787878787878787878787878" + "7878787878787878787878787878787878787878787878787878787878787878" + "7878787878787878787878787878787878787878787878787878787878787878" + "78787878787878787878787878787878787878787878787878787878787878" },
    MarshalTest { in: "" + "xxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxx" + "xxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxx" + "xxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxx" + "xxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxx", out: "138180" + "7878787878787878787878787878787878787878787878787878787878787878" + "7878787878787878787878787878787878787878787878787878787878787878" + "7878787878787878787878787878787878787878787878787878787878787878" + "7878787878787878787878787878787878787878787878787878787878787878" },
    MarshalTest { in: Ia5StringTest { a: "test" }, out: "3006160474657374" },
    MarshalTest { in: OptionalRawValueTest {}, out: "3000" },
    MarshalTest { in: PrintableStringTest { a: "test" }, out: "3006130474657374" },
    MarshalTest { in: PrintableStringTest { a: "test*" }, out: "30071305746573742a" },
    MarshalTest { in: GenericStringTest { a: "test" }, out: "3006130474657374" },
    MarshalTest { in: GenericStringTest { a: "test*" }, out: "30070c05746573742a" },
    MarshalTest { in: GenericStringTest { a: "test&" }, out: "30070c057465737426" },
    MarshalTest { in: RawContentsStruct { raw: nil, a: 64 }, out: "3003020140" },
    MarshalTest { in: RawContentsStruct { raw: [0x30, 3, 1, 2, 3], a: 64 }, out: "3003010203" },
    MarshalTest { in: RawValue { tag: 1, class: 2, is_compound: false, bytes: [1, 2, 3] }, out: "8103010203" },
    MarshalTest { in: [10] as TestSET, out: "310302010a" },
    MarshalTest { in: OmitEmptyTest { a: [] }, out: "3000" },
    MarshalTest { in: OmitEmptyTest { a: ["1"] }, out: "30053003130131" },
    MarshalTest { in: "Σ", out: "0c02cea3" },
    MarshalTest { in: DefaultTest { a: 0 }, out: "3003020100" },
    MarshalTest { in: DefaultTest { a: 1 }, out: "3000" },
    MarshalTest { in: DefaultTest { a: 2 }, out: "3003020102" },
    MarshalTest { in: ApplicationTest { a: 1, b: 2 }, out: "30084001016103020102" },
    MarshalTest { in: PrivateTest { a: 1, b: 2, c: 3, d: 4 }, out: "3011c00101e103020102df1f0103df81000104" },
    MarshalTest { in: NumericStringTest { a: "1 9" }, out: "30051203312039" }
]

export function test_marshal(mutable t: &testing::T) {
    for (i, test) in marshal_tests {
        let (data, err) = marshal(test.in)
        if err != nil {
            t.common.errorf("#%d failed: %s", i, err)
        }
        let (out, _) = hex::decode_string(test.out)
        if not bytes::equal(out, data) {
            t.common.errorf("#%d got: %x want %x\n\t%q\n\t%q", i, data, out, data, out)
        }
    }
}

struct MarshalWithParamsTest {
    in: any,
    params: string,
    out: string,
}

let marshal_with_params_tests: [MarshalWithParamsTest] = [MarshalWithParamsTest { in: IntStruct { a: 10 }, params: "set", out: "310302010a" }, MarshalWithParamsTest { in: IntStruct { a: 10 }, params: "application", out: "600302010a" }, MarshalWithParamsTest { in: IntStruct { a: 10 }, params: "private", out: "e00302010a" }]

export function test_marshal_with_params(mutable t: &testing::T) {
    for (i, test) in marshal_with_params_tests {
        let (data, err) = marshal_with_params(test.in, test.params)
        if err != nil {
            t.common.errorf("#%d failed: %s", i, err)
        }
        let (out, _) = hex::decode_string(test.out)
        if not bytes::equal(out, data) {
            t.common.errorf("#%d got: %x want %x\n\t%q\n\t%q", i, data, out, data, out)
        }
    }
}

struct MarshalErrTest {
    in: any,
    err: string,
}

let marshal_err_tests: [MarshalErrTest] = [MarshalErrTest { in: BigIntStruct { a: nil }, err: "empty integer" }, MarshalErrTest { in: NumericStringTest { a: "a" }, err: "invalid character" }, MarshalErrTest { in: Ia5StringTest { a: "\xb0" }, err: "invalid character" }, MarshalErrTest { in: PrintableStringTest { a: "!" }, err: "invalid character" }]

export function test_marshal_error(mutable t: &testing::T) {
    for (i, test) in marshal_err_tests {
        let (_, err) = marshal(test.in)
        if err == nil {
            t.common.errorf("#%d should fail, but success", i)
            continue
        }
        if not strings::contains(err.error(), test.err) {
            t.common.errorf("#%d got: %v want %v", i, err, test.err)
        }
    }
}

export function test_invalid_utf8(mutable t: &testing::T) {
    let (_, err) = marshal([0xff, 0xff] as string)
    if err == nil {
        t.common.errorf("invalid UTF8 string was accepted")
    }
}

export function test_marshal_oid(mutable t: &testing::T) {
    let marshal_tests_oid: [MarshalTest] = [MarshalTest { in: "\x06\x01\x30" as [byte], out: "0403060130" }, MarshalTest { in: "\x06\x010" as [byte], out: "0403060130" }, MarshalTest { in: [2, 999, 3] as ObjectIdentifier, out: "0603883703" }, MarshalTest { in: [0, 0] as ObjectIdentifier, out: "060100" }]
    for (i, test) in marshal_tests_oid {
        let (data, err) = marshal(test.in)
        if err != nil {
            t.common.errorf("#%d failed: %s", i, err)
        }
        let (out, _) = hex::decode_string(test.out)
        if not bytes::equal(out, data) {
            t.common.errorf("#%d got: %x want %x\n\t%q\n\t%q", i, data, out, data, out)
        }
    }
}

export function test_issue11130(mutable t: &testing::T) {
    let data = "\x06\x010" as [byte]
    let mutable v: any = nil
    let (_, mutable err) = unmarshal(data, &v)
    if err != nil {
        t.common.errorf("%v", err)
        return
    }
    if reflect::type_of(v).string() != reflect::type_of([]).string() {
        t.common.errorf("marshal OID returned an invalid type")
        return
    }
    let mutable data1: [byte] = nil
    (data1, err) = marshal(v)
    if err != nil {
        t.common.errorf("%v", err)
        return
    }
    if not bytes::equal(data, data1) {
        t.common.errorf("got: %q, want: %q \n", data1, data)
        return
    }
    let mutable v1: any = nil
    (_, err) = unmarshal(data1, &v1)
    if err != nil {
        t.common.errorf("%v", err)
        return
    }
    if not reflect::deep_equal(v, v1) {
        t.common.errorf("got: %#v data=%q, want : %#v data=%q\n ", v1, data1, v, data)
    }
}

export function test_issue68241(mutable t: &testing::T) {
    for (i, want) in [false, true] {
        let (data, mutable err) = marshal(want)
        if err != nil {
            t.common.errorf("cannot Marshal: %v", err)
            return
        }
        let mutable got: any = nil
        (_, err) = unmarshal(data, &got)
        if err != nil {
            t.common.errorf("cannot Unmarshal: %v", err)
            return
        }
        if not reflect::deep_equal(got, want) {
            t.common.errorf("#%d Unmarshal, got: %v, want: %v", i, got, want)
        }
    }
}

export function benchmark_marshal(mutable b: &testing::B) {
    b.report_allocs()
    {
        let mutable i = 0
        while i < b.n {
            for test in marshal_tests {
                marshal(test.in)
            }
            i += 1
        }
    }
}

export function test_set_encoder(mutable t: &testing::T) {
    let test_struct = struct { export strings: [string] } { strings: ["a", "aa", "b", "bb", "c", "cc"] }
    let (output, mutable err) = marshal(test_struct)
    if err != nil {
        t.common.errorf("%v", err)
    }
    let expected_order = ["a", "b", "c", "aa", "bb", "cc"]
    let mutable result_struct = struct { export strings: [string] } {}
    let mutable rest: [byte] = nil
    (rest, err) = unmarshal(output, &result_struct)
    if err != nil {
        t.common.errorf("%v", err)
    }
    if rest.length() != 0 {
        t.common.error("Unmarshal returned extra garbage")
    }
    if not slices::equal(expected_order, result_struct.strings) {
        t.common.errorf("Unexpected SET content. got: %s, want: %s", result_struct.strings, expected_order)
    }
}

export function test_set_encoder_set_slice_suffix(mutable t: &testing::T) {
    type TestSetSET = [string]
    let test_set = ["a", "aa", "b", "bb", "c", "cc"]
    let (output, mutable err) = marshal(test_set)
    if err != nil {
        t.common.errorf("%v", err)
    }
    let expected_order = ["a", "b", "c", "aa", "bb", "cc"]
    let mutable result_set: TestSetSET = nil
    let mutable rest: [byte] = nil
    (rest, err) = unmarshal(output, &result_set)
    if err != nil {
        t.common.errorf("%v", err)
    }
    if rest.length() != 0 {
        t.common.error("Unmarshal returned extra garbage")
    }
    if not reflect::deep_equal(expected_order, result_set) {
        t.common.errorf("Unexpected SET content. got: %s, want: %s", result_set, expected_order)
    }
}

export function benchmark_unmarshal(mutable b: &testing::B) {
    b.report_allocs()
    struct TestCase {
        in: [byte],
        out: any,
    }
    let mutable test_data: [TestCase] = nil
    for test in unmarshal_test_data {
        let pv = reflect::new(reflect::type_of(test.out).elem())
        let in_copy = ([byte])::with_length(test.in.length())
        in_copy.copy_from(test.in)
        let out_copy = pv.interface()
        test_data = test_data.appending(TestCase { in: in_copy, out: out_copy })
    }
    b.reset_timer()
    {
        let mutable i = 0
        while i < b.n {
            for test_case in test_data {
                (_, _) = unmarshal(test_case.in, test_case.out)
            }
            i += 1
        }
    }
}

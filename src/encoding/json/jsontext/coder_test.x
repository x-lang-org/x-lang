// Copyright 2020 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.
//x:build goexperiment.jsonv2

// X 0.0.1 — src/encoding/json/jsontext/coder_test.x
module jsontext

import bytes
import errors
import io
import math
import math.rand
import path
import reflect
import strings
import testing
import encoding.json.internal.jsontest
import encoding.json.internal.jsonwire

export function e(err: Error) -> &SyntacticError {
    return &SyntacticError { err: err }
}

function new_invalid_character_error(prefix: string, where: string) -> &SyntacticError {
    return e(jsonwire::new_invalid_character_error(prefix, where))
}

function new_invalid_escape_sequence_error(what: string) -> &SyntacticError {
    return e(jsonwire::new_invalid_escape_sequence_error(what))
}

function (mutable e: &SyntacticError).with_pos(prefix: string, pointer: Pointer) -> &SyntacticError {
    e.byte_offset = prefix.length() as int64
    e.json_pointer = pointer
    return e
}

function equal_error(x: Error, y: Error) -> boolean {
    return reflect::deep_equal(x, y)
}

let mutable zero_token: Token

let mutable zero_value: Value

// TokOrVal is either a Token or a Value.
interface TokOrVal {
    function kind() -> Kind
}

struct CoderTestdataEntry {
    name: jsontest::CaseName,
    in: string,
    out_compacted: string,
    out_escaped: string,
    out_indented: string,
    out_canonicalized: string,
    tokens: [Token],
    pointers: [Pointer],
}

let coder_testdata: [CoderTestdataEntry] = [CoderTestdataEntry { name: jsontest::name("Null"), in: " null ", out_compacted: "null", tokens: [null], pointers: [""] }, CoderTestdataEntry { name: jsontest::name("False"), in: " false ", out_compacted: "false", tokens: [false_val] }, CoderTestdataEntry { name: jsontest::name("True"), in: " true ", out_compacted: "true", tokens: [true_val] }, CoderTestdataEntry {
    name: jsontest::name("EmptyString"),
    in: " \"\" ",
    out_compacted: "\"\"",
    tokens: [string_val("")],
}, CoderTestdataEntry {
    name: jsontest::name("SimpleString"),
    in: " \"abcdefghijklmnopqrstuvwxyzABCDEFGHIJKLMNOPQRSTUVWXYZ\" ",
    out_compacted: "\"abcdefghijklmnopqrstuvwxyzABCDEFGHIJKLMNOPQRSTUVWXYZ\"",
    out_escaped: "\"\\u0061\\u0062\\u0063\\u0064\\u0065\\u0066\\u0067\\u0068\\u0069\\u006a\\u006b\\u006c\\u006d\\u006e\\u006f\\u0070\\u0071\\u0072\\u0073\\u0074\\u0075\\u0076\\u0077\\u0078\\u0079\\u007a\\u0041\\u0042\\u0043\\u0044\\u0045\\u0046\\u0047\\u0048\\u0049\\u004a\\u004b\\u004c\\u004d\\u004e\\u004f\\u0050\\u0051\\u0052\\u0053\\u0054\\u0055\\u0056\\u0057\\u0058\\u0059\\u005a\"",
    tokens: [string_val("abcdefghijklmnopqrstuvwxyzABCDEFGHIJKLMNOPQRSTUVWXYZ")],
}, CoderTestdataEntry {
    name: jsontest::name("ComplicatedString"),
    in: " \"Hello, 世界 🌟★☆✩🌠 " + "\u0080\u00f6\u20ac\ud799\ue000\ufb33\ufffd\U0001f602" + " \\ud800\\udead \\\"\\\\\\/\\b\\f\\n\\r\\t \\u0022\\u005c\\u002f\\u0008\\u000c\\u000a\\u000d\\u0009\" ",
    out_compacted: "\"Hello, 世界 🌟★☆✩🌠 " + "\u0080\u00f6\u20ac\ud799\ue000\ufb33\ufffd\U0001f602" + " 𐊭 \\\"\\\\/\\b\\f\\n\\r\\t \\\"\\\\/\\b\\f\\n\\r\\t\"",
    out_escaped: "\"\\u0048\\u0065\\u006c\\u006c\\u006f\\u002c\\u0020\\u4e16\\u754c\\u0020\\ud83c\\udf1f\\u2605\\u2606\\u2729\\ud83c\\udf20\\u0020\\u0080\\u00f6\\u20ac\\ud799\\ue000\\ufb33\\ufffd\\ud83d\\ude02\\u0020\\ud800\\udead\\u0020\\u0022\\u005c\\u002f\\u0008\\u000c\\u000a\\u000d\\u0009\\u0020\\u0022\\u005c\\u002f\\u0008\\u000c\\u000a\\u000d\\u0009\"",
    out_canonicalized: "\"Hello, 世界 🌟★☆✩🌠 \u0080ö€힙\ue000דּ�😂 𐊭 \\\"\\\\/\\b\\f\\n\\r\\t \\\"\\\\/\\b\\f\\n\\r\\t\"",
    tokens: [raw_token("\"Hello, 世界 🌟★☆✩🌠 " + "\u0080\u00f6\u20ac\ud799\ue000\ufb33\ufffd\U0001f602" + " 𐊭 \\\"\\\\/\\b\\f\\n\\r\\t \\\"\\\\/\\b\\f\\n\\r\\t\"")],
}, CoderTestdataEntry { name: jsontest::name("ZeroNumber"), in: " 0 ", out_compacted: "0", tokens: [uint_val(0)] }, CoderTestdataEntry {
    name: jsontest::name("SimpleNumber"),
    in: " 123456789 ",
    out_compacted: "123456789",
    tokens: [uint_val(123456789)],
}, CoderTestdataEntry {
    name: jsontest::name("NegativeNumber"),
    in: " -123456789 ",
    out_compacted: "-123456789",
    tokens: [int_val(-123456789)],
}, CoderTestdataEntry {
    name: jsontest::name("FractionalNumber"),
    in: " 0.123456789 ",
    out_compacted: "0.123456789",
    tokens: [float_val(0.123456789)],
}, CoderTestdataEntry {
    name: jsontest::name("ExponentNumber"),
    in: " 0e12456789 ",
    out_compacted: "0e12456789",
    out_canonicalized: "0",
    tokens: [raw_token("0e12456789")],
}, CoderTestdataEntry {
    name: jsontest::name("ExponentNumberP"),
    in: " 0e+12456789 ",
    out_compacted: "0e+12456789",
    out_canonicalized: "0",
    tokens: [raw_token("0e+12456789")],
}, CoderTestdataEntry {
    name: jsontest::name("ExponentNumberN"),
    in: " 0e-12456789 ",
    out_compacted: "0e-12456789",
    out_canonicalized: "0",
    tokens: [raw_token("0e-12456789")],
}, CoderTestdataEntry {
    name: jsontest::name("ComplicatedNumber"),
    in: " -123456789.987654321E+0123456789 ",
    out_compacted: "-123456789.987654321E+0123456789",
    out_canonicalized: "-1.7976931348623157e+308",
    tokens: [raw_token("-123456789.987654321E+0123456789")],
}, CoderTestdataEntry {
    name: jsontest::name("Numbers"),
    in: " [\n\t\t0, -0, 0.0, -0.0, 1.00000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000001, 1e1000,\n\t\t-5e-324, 1e+100, 1.7976931348623157e+308,\n\t\t9007199254740990, 9007199254740991, 9007199254740992, 9007199254740993, 9007199254740994,\n\t\t-9223372036854775808, 9223372036854775807, 0, 18446744073709551615\n\t] ",
    out_compacted: "[0,-0,0.0,-0.0,1.00000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000001,1e1000,-5e-324,1e+100,1.7976931348623157e+308,9007199254740990,9007199254740991,9007199254740992,9007199254740993,9007199254740994,-9223372036854775808,9223372036854775807,0,18446744073709551615]",
    out_indented: "[\n\t    0,\n\t    -0,\n\t    0.0,\n\t    -0.0,\n\t    1.00000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000001,\n\t    1e1000,\n\t    -5e-324,\n\t    1e+100,\n\t    1.7976931348623157e+308,\n\t    9007199254740990,\n\t    9007199254740991,\n\t    9007199254740992,\n\t    9007199254740993,\n\t    9007199254740994,\n\t    -9223372036854775808,\n\t    9223372036854775807,\n\t    0,\n\t    18446744073709551615\n\t]",
    out_canonicalized: "[0,0,0,0,1,1.7976931348623157e+308,-5e-324,1e+100,1.7976931348623157e+308,9007199254740990,9007199254740991,9007199254740992,9007199254740992,9007199254740994,-9223372036854776000,9223372036854776000,0,18446744073709552000]",
    tokens: [
        begin_array, float_val(0), float_val(math::copysign(0, -1)), raw_token("0.0"),
        raw_token("-0.0"),
        raw_token("1.00000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000001"),
        raw_token("1e1000"), float_val(-5e-324), float_val(1e100),
        float_val(1.7976931348623157e+308), float_val(9007199254740990),
        float_val(9007199254740991), float_val(9007199254740992), raw_token("9007199254740993"),
        raw_token("9007199254740994"), int_val(MIN_INT64), int_val(MAX_INT64),
        uint_val(MIN_UINT64), uint_val(MAX_UINT64), end_array
    ],
    pointers: [
        "", "/0", "/1", "/2", "/3", "/4", "/5", "/6", "/7", "/8", "/9", "/10", "/11", "/12", "/13",
        "/14", "/15", "/16", "/17", ""
    ],
}, CoderTestdataEntry {
    name: jsontest::name("ObjectN0"),
    in: " { } ",
    out_compacted: "{}",
    tokens: [begin_object, end_object],
    pointers: ["", ""],
}, CoderTestdataEntry {
    name: jsontest::name("ObjectN1"),
    in: " { \"0\" : 0 } ",
    out_compacted: "{\"0\":0}",
    out_escaped: "{\"\\u0030\":0}",
    out_indented: "{\n\t    \"0\": 0\n\t}",
    tokens: [begin_object, string_val("0"), uint_val(0), end_object],
    pointers: ["", "/0", "/0", ""],
}, CoderTestdataEntry {
    name: jsontest::name("ObjectN2"),
    in: " { \"0\" : 0 , \"1\" : 1 } ",
    out_compacted: "{\"0\":0,\"1\":1}",
    out_escaped: "{\"\\u0030\":0,\"\\u0031\":1}",
    out_indented: "{\n\t    \"0\": 0,\n\t    \"1\": 1\n\t}",
    tokens: [begin_object, string_val("0"), uint_val(0), string_val("1"), uint_val(1), end_object],
    pointers: ["", "/0", "/0", "/1", "/1", ""],
}, CoderTestdataEntry {
    name: jsontest::name("ObjectNested"),
    in: " { \"0\" : { \"1\" : { \"2\" : { \"3\" : { \"4\" : {  } } } } } } ",
    out_compacted: "{\"0\":{\"1\":{\"2\":{\"3\":{\"4\":{}}}}}}",
    out_escaped: "{\"\\u0030\":{\"\\u0031\":{\"\\u0032\":{\"\\u0033\":{\"\\u0034\":{}}}}}}",
    out_indented: "{\n\t    \"0\": {\n\t        \"1\": {\n\t            \"2\": {\n\t                \"3\": {\n\t                    \"4\": {}\n\t                }\n\t            }\n\t        }\n\t    }\n\t}",
    tokens: [
        begin_object, string_val("0"), begin_object, string_val("1"), begin_object,
        string_val("2"), begin_object, string_val("3"), begin_object, string_val("4"),
        begin_object, end_object, end_object, end_object, end_object, end_object, end_object
    ],
    pointers: [
        "", "/0", "/0", "/0/1", "/0/1", "/0/1/2", "/0/1/2", "/0/1/2/3", "/0/1/2/3", "/0/1/2/3/4",
        "/0/1/2/3/4", "/0/1/2/3/4", "/0/1/2/3", "/0/1/2", "/0/1", "/0", ""
    ],
}, CoderTestdataEntry {
    name: jsontest::name("ObjectSuperNested"),
    in: "{\"\": {\n\t\t\"44444\": {\n\t\t\t\"6666666\":  \"ccccccc\",\n\t\t\t\"77777777\": \"bb\",\n\t\t\t\"555555\":   \"aaaa\"\n\t\t},\n\t\t\"0\": {\n\t\t\t\"3333\": \"bbb\",\n\t\t\t\"11\":   \"\",\n\t\t\t\"222\":  \"aaaaa\"\n\t\t}\n\t}}",
    out_compacted: "{\"\":{\"44444\":{\"6666666\":\"ccccccc\",\"77777777\":\"bb\",\"555555\":\"aaaa\"},\"0\":{\"3333\":\"bbb\",\"11\":\"\",\"222\":\"aaaaa\"}}}",
    out_escaped: "{\"\":{\"\\u0034\\u0034\\u0034\\u0034\\u0034\":{\"\\u0036\\u0036\\u0036\\u0036\\u0036\\u0036\\u0036\":\"\\u0063\\u0063\\u0063\\u0063\\u0063\\u0063\\u0063\",\"\\u0037\\u0037\\u0037\\u0037\\u0037\\u0037\\u0037\\u0037\":\"\\u0062\\u0062\",\"\\u0035\\u0035\\u0035\\u0035\\u0035\\u0035\":\"\\u0061\\u0061\\u0061\\u0061\"},\"\\u0030\":{\"\\u0033\\u0033\\u0033\\u0033\":\"\\u0062\\u0062\\u0062\",\"\\u0031\\u0031\":\"\",\"\\u0032\\u0032\\u0032\":\"\\u0061\\u0061\\u0061\\u0061\\u0061\"}}}",
    out_indented: "{\n\t    \"\": {\n\t        \"44444\": {\n\t            \"6666666\": \"ccccccc\",\n\t            \"77777777\": \"bb\",\n\t            \"555555\": \"aaaa\"\n\t        },\n\t        \"0\": {\n\t            \"3333\": \"bbb\",\n\t            \"11\": \"\",\n\t            \"222\": \"aaaaa\"\n\t        }\n\t    }\n\t}",
    out_canonicalized: "{\"\":{\"0\":{\"11\":\"\",\"222\":\"aaaaa\",\"3333\":\"bbb\"},\"44444\":{\"555555\":\"aaaa\",\"6666666\":\"ccccccc\",\"77777777\":\"bb\"}}}",
    tokens: [
        begin_object, string_val(""), begin_object, string_val("44444"), begin_object,
        string_val("6666666"), string_val("ccccccc"), string_val("77777777"), string_val("bb"),
        string_val("555555"), string_val("aaaa"), end_object, string_val("0"), begin_object,
        string_val("3333"), string_val("bbb"), string_val("11"), string_val(""), string_val("222"),
        string_val("aaaaa"), end_object, end_object, end_object
    ],
    pointers: [
        "", "/", "/", "//44444", "//44444", "//44444/6666666", "//44444/6666666",
        "//44444/77777777", "//44444/77777777", "//44444/555555", "//44444/555555", "//44444",
        "//0", "//0", "//0/3333", "//0/3333", "//0/11", "//0/11", "//0/222", "//0/222", "//0", "/",
        ""
    ],
}, CoderTestdataEntry {
    name: jsontest::name("ArrayN0"),
    in: " [ ] ",
    out_compacted: "[]",
    tokens: [begin_array, end_array],
    pointers: ["", ""],
}, CoderTestdataEntry {
    name: jsontest::name("ArrayN1"),
    in: " [ 0 ] ",
    out_compacted: "[0]",
    out_indented: "[\n\t    0\n\t]",
    tokens: [begin_array, uint_val(0), end_array],
    pointers: ["", "/0", ""],
}, CoderTestdataEntry {
    name: jsontest::name("ArrayN2"),
    in: " [ 0 , 1 ] ",
    out_compacted: "[0,1]",
    out_indented: "[\n\t    0,\n\t    1\n\t]",
    tokens: [begin_array, uint_val(0), uint_val(1), end_array],
}, CoderTestdataEntry {
    name: jsontest::name("ArrayNested"),
    in: " [ [ [ [ [ ] ] ] ] ] ",
    out_compacted: "[[[[[]]]]]",
    out_indented: "[\n\t    [\n\t        [\n\t            [\n\t                []\n\t            ]\n\t        ]\n\t    ]\n\t]",
    tokens: [
        begin_array, begin_array, begin_array, begin_array, begin_array, end_array, end_array,
        end_array, end_array, end_array
    ],
    pointers: ["", "/0", "/0/0", "/0/0/0", "/0/0/0/0", "/0/0/0/0", "/0/0/0", "/0/0", "/0", ""],
}, CoderTestdataEntry {
    name: jsontest::name("Everything"),
    in: " {\n\t\t\"literals\" : [ null , false , true ],\n\t\t\"string\" : \"Hello, 世界\" ,\n\t\t\"number\" : 3.14159 ,\n\t\t\"arrayN0\" : [ ] ,\n\t\t\"arrayN1\" : [ 0 ] ,\n\t\t\"arrayN2\" : [ 0 , 1 ] ,\n\t\t\"objectN0\" : { } ,\n\t\t\"objectN1\" : { \"0\" : 0 } ,\n\t\t\"objectN2\" : { \"0\" : 0 , \"1\" : 1 }\n\t} ",
    out_compacted: "{\"literals\":[null,false,true],\"string\":\"Hello, 世界\",\"number\":3.14159,\"arrayN0\":[],\"arrayN1\":[0],\"arrayN2\":[0,1],\"objectN0\":{},\"objectN1\":{\"0\":0},\"objectN2\":{\"0\":0,\"1\":1}}",
    out_escaped: "{\"\\u006c\\u0069\\u0074\\u0065\\u0072\\u0061\\u006c\\u0073\":[null,false,true],\"\\u0073\\u0074\\u0072\\u0069\\u006e\\u0067\":\"\\u0048\\u0065\\u006c\\u006c\\u006f\\u002c\\u0020\\u4e16\\u754c\",\"\\u006e\\u0075\\u006d\\u0062\\u0065\\u0072\":3.14159,\"\\u0061\\u0072\\u0072\\u0061\\u0079\\u004e\\u0030\":[],\"\\u0061\\u0072\\u0072\\u0061\\u0079\\u004e\\u0031\":[0],\"\\u0061\\u0072\\u0072\\u0061\\u0079\\u004e\\u0032\":[0,1],\"\\u006f\\u0062\\u006a\\u0065\\u0063\\u0074\\u004e\\u0030\":{},\"\\u006f\\u0062\\u006a\\u0065\\u0063\\u0074\\u004e\\u0031\":{\"\\u0030\":0},\"\\u006f\\u0062\\u006a\\u0065\\u0063\\u0074\\u004e\\u0032\":{\"\\u0030\":0,\"\\u0031\":1}}",
    out_indented: "{\n\t    \"literals\": [\n\t        null,\n\t        false,\n\t        true\n\t    ],\n\t    \"string\": \"Hello, 世界\",\n\t    \"number\": 3.14159,\n\t    \"arrayN0\": [],\n\t    \"arrayN1\": [\n\t        0\n\t    ],\n\t    \"arrayN2\": [\n\t        0,\n\t        1\n\t    ],\n\t    \"objectN0\": {},\n\t    \"objectN1\": {\n\t        \"0\": 0\n\t    },\n\t    \"objectN2\": {\n\t        \"0\": 0,\n\t        \"1\": 1\n\t    }\n\t}",
    out_canonicalized: "{\"arrayN0\":[],\"arrayN1\":[0],\"arrayN2\":[0,1],\"literals\":[null,false,true],\"number\":3.14159,\"objectN0\":{},\"objectN1\":{\"0\":0},\"objectN2\":{\"0\":0,\"1\":1},\"string\":\"Hello, 世界\"}",
    tokens: [
        begin_object, string_val("literals"), begin_array, null, false_val, true_val, end_array,
        string_val("string"), string_val("Hello, 世界"), string_val("number"),
        float_val(3.14159), string_val("arrayN0"), begin_array, end_array, string_val("arrayN1"),
        begin_array, uint_val(0), end_array, string_val("arrayN2"), begin_array, uint_val(0),
        uint_val(1), end_array, string_val("objectN0"), begin_object, end_object,
        string_val("objectN1"), begin_object, string_val("0"), uint_val(0), end_object,
        string_val("objectN2"), begin_object, string_val("0"), uint_val(0), string_val("1"),
        uint_val(1), end_object, end_object
    ],
    pointers: [
        "", "/literals", "/literals", "/literals/0", "/literals/1", "/literals/2", "/literals",
        "/string", "/string", "/number", "/number", "/arrayN0", "/arrayN0", "/arrayN0", "/arrayN1",
        "/arrayN1", "/arrayN1/0", "/arrayN1", "/arrayN2", "/arrayN2", "/arrayN2/0", "/arrayN2/1",
        "/arrayN2", "/objectN0", "/objectN0", "/objectN0", "/objectN1", "/objectN1", "/objectN1/0",
        "/objectN1/0", "/objectN1", "/objectN2", "/objectN2", "/objectN2/0", "/objectN2/0",
        "/objectN2/1", "/objectN2/1", "/objectN2", ""
    ],
}]

// test_coder_interleaved tests that we can interleave calls that operate on
// tokens and raw values. The only error condition is trying to operate on a
// raw value when the next token is an end of object or array.
export function test_coder_interleaved(mutable t: &testing::T) {
    for td in coder_testdata {
        for mode_name in (([string]) { "TokenFirst", "ValueFirst", "TokenDelims" }) {
            t.run(path::join(td.name.name, mode_name), function(t: &testing::T) {
                test_coder_interleaved_inner(t, td.name.where, mode_name, td)
            })
        }
    }
}

function test_coder_interleaved_inner(mutable t: &testing::T, where: jsontest::CasePos, mode_name: string, td: CoderTestdataEntry) {
    let src = strings::new_reader(td.in)
    let mutable dst = &bytes::Buffer {}
    let mutable dec = new_decoder(src)
    let mutable enc = new_encoder(dst)
    let mutable tick_tock = mode_name == "TokenFirst"
    loop {
        if mode_name == "TokenDelims" {
            when dec.peek_kind() is {
                '{' | '}' | '[' | ']' => {
                    tick_tock = true
                }
                _ => {
                    tick_tock = false
                }
            }
        }
        if tick_tock {
            let (tok, err) = dec.read_token()
            if err != nil {
                if err == io::eof {
                    break
                }
                t.fatalf("%s: Decoder.ReadToken error: %v", where, err)
            }
            {
                let err = enc.write_token(tok)
                if err != nil {
                    t.fatalf("%s: Encoder.WriteToken error: %v", where, err)
                }
            }
        } else {
            let (val, err) = dec.read_value()
            if err != nil {
                let expect_error = dec.peek_kind() == '}' or dec.peek_kind() == ']'
                if expect_error {
                    {
                        let (_, ok) = errors::as_type<&SyntacticError>(err)
                        if not ok {
                            t.fatalf("%s: Decoder.ReadToken error is %T, want %T", where, err, &SyntacticError {})
                        }
                    }
                    tick_tock = not tick_tock
                    continue
                }
                if err == io::eof {
                    break
                }
                t.fatalf("%s: Decoder.ReadValue error: %v", where, err)
            }
            {
                let err = enc.write_value(val)
                if err != nil {
                    t.fatalf("%s: Encoder.WriteValue error: %v", where, err)
                }
            }
        }
        tick_tock = not tick_tock
    }
    let got = dst.string()
    let want = td.out_compacted + "\n"
    if got != want {
        t.fatalf("%s: output mismatch:\ngot  %q\nwant %q", where, got, want)
    }
}

export function test_coder_stack_pointer(mutable t: &testing::T) {
    let tests: [struct { token: Token, want: Pointer }] = [
        struct { token: Token, want: Pointer } { token: null, want: "" },
        struct { token: Token, want: Pointer } { token: begin_array, want: "" },
        struct { token: Token, want: Pointer } { token: end_array, want: "" },
        struct { token: Token, want: Pointer } { token: begin_array, want: "" },
        struct { token: Token, want: Pointer } { token: bool_val(true), want: "/0" },
        struct { token: Token, want: Pointer } { token: end_array, want: "" },
        struct { token: Token, want: Pointer } { token: begin_array, want: "" },
        struct { token: Token, want: Pointer } { token: string_val("hello"), want: "/0" },
        struct { token: Token, want: Pointer } { token: string_val("goodbye"), want: "/1" },
        struct { token: Token, want: Pointer } { token: end_array, want: "" },
        struct { token: Token, want: Pointer } { token: begin_object, want: "" },
        struct { token: Token, want: Pointer } { token: end_object, want: "" },
        struct { token: Token, want: Pointer } { token: begin_object, want: "" },
        struct { token: Token, want: Pointer } { token: string_val("hello"), want: "/hello" },
        struct { token: Token, want: Pointer } { token: string_val("goodbye"), want: "/hello" },
        struct { token: Token, want: Pointer } { token: end_object, want: "" },
        struct { token: Token, want: Pointer } { token: begin_object, want: "" },
        struct { token: Token, want: Pointer } { token: string_val(""), want: "/" },
        struct { token: Token, want: Pointer } { token: null, want: "/" },
        struct { token: Token, want: Pointer } { token: string_val("0"), want: "/0" },
        struct { token: Token, want: Pointer } { token: null, want: "/0" },
        struct { token: Token, want: Pointer } { token: string_val("~"), want: "/~0" },
        struct { token: Token, want: Pointer } { token: null, want: "/~0" },
        struct { token: Token, want: Pointer } { token: string_val("/"), want: "/~1" },
        struct { token: Token, want: Pointer } { token: null, want: "/~1" },
        struct { token: Token, want: Pointer } { token: string_val("a//b~/c/~d~~e"), want: "/a~1~1b~0~1c~1~0d~0~0e" },
        struct { token: Token, want: Pointer } { token: null, want: "/a~1~1b~0~1c~1~0d~0~0e" },
        struct { token: Token, want: Pointer } { token: string_val(" \r\n\t"), want: "/ \r\n\t" },
        struct { token: Token, want: Pointer } { token: null, want: "/ \r\n\t" },
        struct { token: Token, want: Pointer } { token: end_object, want: "" },
        struct { token: Token, want: Pointer } { token: begin_array, want: "" },
        struct { token: Token, want: Pointer } { token: begin_object, want: "/0" },
        struct { token: Token, want: Pointer } { token: string_val(""), want: "/0/" },
        struct { token: Token, want: Pointer } { token: begin_array, want: "/0/" },
        struct { token: Token, want: Pointer } { token: begin_object, want: "/0//0" },
        struct { token: Token, want: Pointer } { token: string_val("#"), want: "/0//0/#" },
        struct { token: Token, want: Pointer } { token: null, want: "/0//0/#" },
        struct { token: Token, want: Pointer } { token: end_object, want: "/0//0" },
        struct { token: Token, want: Pointer } { token: end_array, want: "/0/" },
        struct { token: Token, want: Pointer } { token: end_object, want: "/0" },
        struct { token: Token, want: Pointer } { token: end_array, want: "" }
    ]
    for allow_dupes in (([boolean]) { false, true }) {
        let mutable name: string = ""
        when allow_dupes is {
            false => {
                name = "RejectDuplicateNames"
            }
            true => {
                name = "AllowDuplicateNames"
            }
        }
        t.run(name, function(mutable t: &testing::T) {
            let bb = &bytes::Buffer {}
            let mutable enc = new_encoder(bb, allow_duplicate_names(allow_dupes))
            for (i, tt) in tests {
                {
                    let err = enc.write_token(tt.token)
                    if err != nil {
                        t.fatalf("%d: Encoder.WriteToken error: %v", i, err)
                    }
                }
                {
                    let got = enc.stack_pointer()
                    if got != tests[i].want {
                        t.fatalf("%d: Encoder.StackPointer = %v, want %v", i, got, tests[i].want)
                    }
                }
            }
            let mutable dec = new_decoder(bb, allow_duplicate_names(allow_dupes))
            for i in 0..<tests.length() {
                {
                    let (_, err) = dec.read_token()
                    if err != nil {
                        t.fatalf("%d: Decoder.ReadToken error: %v", i, err)
                    }
                }
                {
                    let got = dec.stack_pointer()
                    if got != tests[i].want {
                        t.fatalf("%d: Decoder.StackPointer = %v, want %v", i, got, tests[i].want)
                    }
                }
            }
        })
    }
}

export function test_coder_max_depth(mutable t: &testing::T) {
    let trim_array = function(b: [byte]) -> [byte] {
        return b["[".length()..<b.length() - "]".length()]
    }
    let max_arrays = (strings::repeat("[", MAX_NESTING_DEPTH + 1) + strings::repeat("]", MAX_NESTING_DEPTH + 1)) as [byte]
    let trim_object = function(b: [byte]) -> [byte] {
        return b["{\"\":".length()..<b.length() - "}".length()]
    }
    let max_objects = (strings::repeat("{\"\":", MAX_NESTING_DEPTH + 1) + "\"\"" + strings::repeat("}", MAX_NESTING_DEPTH + 1)) as [byte]
    t.run("Decoder", function(mutable t: &testing::T) {
        let mutable dec = Decoder {}
        let check_read_token = function(mutable t: &testing::T, want_kind: Kind, want_err: Error) {
            t.helper()
            {
                let (tok, err) = dec.read_token()
                if tok.kind() != want_kind or not equal_error(err, want_err) {
                    t.fatalf("Decoder.ReadToken = (%q, %v), want (%q, %v)", tok.kind() as byte, err, want_kind as byte, want_err)
                }
            }
        }
        let check_read_value = function(mutable t: &testing::T, want_len: integer, want_err: Error) {
            t.helper()
            {
                let (val, err) = dec.read_value()
                if val.length() != want_len or not equal_error(err, want_err) {
                    t.fatalf("Decoder.ReadValue = (%d, %v), want (%d, %v)", val.length(), err, want_len, want_err)
                }
            }
        }
        t.run("ArraysValid/SingleValue", function(t: &testing::T) {
            dec.s.reset(trim_array(max_arrays), nil)
            check_read_value(t, MAX_NESTING_DEPTH * "[]".length(), nil)
        })
        t.run("ArraysValid/TokenThenValue", function(t: &testing::T) {
            dec.s.reset(trim_array(max_arrays), nil)
            check_read_token(t, '[', nil)
            check_read_value(t, (MAX_NESTING_DEPTH - 1) * "[]".length(), nil)
            check_read_token(t, ']', nil)
        })
        t.run("ArraysValid/AllTokens", function(t: &testing::T) {
            dec.s.reset(trim_array(max_arrays), nil)
            for _ in 0..<MAX_NESTING_DEPTH {
                check_read_token(t, '[', nil)
            }
            for _ in 0..<MAX_NESTING_DEPTH {
                check_read_token(t, ']', nil)
            }
        })
        let mutable want_err = &SyntacticError { byte_offset: MAX_NESTING_DEPTH, json_pointer: strings::repeat("/0", MAX_NESTING_DEPTH) as Pointer, err: err_max_depth }
        t.run("ArraysInvalid/SingleValue", function(t: &testing::T) {
            dec.s.reset(max_arrays, nil)
            check_read_value(t, 0, want_err)
        })
        t.run("ArraysInvalid/TokenThenValue", function(t: &testing::T) {
            dec.s.reset(max_arrays, nil)
            check_read_token(t, '[', nil)
            check_read_value(t, 0, want_err)
        })
        t.run("ArraysInvalid/AllTokens", function(t: &testing::T) {
            dec.s.reset(max_arrays, nil)
            for _ in 0..<MAX_NESTING_DEPTH {
                check_read_token(t, '[', nil)
            }
            check_read_value(t, 0, want_err)
        })
        t.run("ObjectsValid/SingleValue", function(t: &testing::T) {
            dec.s.reset(trim_object(max_objects), nil)
            check_read_value(t, MAX_NESTING_DEPTH * "{\"\":}".length() + "\"\"".length(), nil)
        })
        t.run("ObjectsValid/TokenThenValue", function(t: &testing::T) {
            dec.s.reset(trim_object(max_objects), nil)
            check_read_token(t, '{', nil)
            check_read_token(t, '"', nil)
            check_read_value(t, (MAX_NESTING_DEPTH - 1) * "{\"\":}".length() + "\"\"".length(), nil)
            check_read_token(t, '}', nil)
        })
        t.run("ObjectsValid/AllTokens", function(t: &testing::T) {
            dec.s.reset(trim_object(max_objects), nil)
            for _ in 0..<MAX_NESTING_DEPTH {
                check_read_token(t, '{', nil)
                check_read_token(t, '"', nil)
            }
            check_read_token(t, '"', nil)
            for _ in 0..<MAX_NESTING_DEPTH {
                check_read_token(t, '}', nil)
            }
        })
        want_err = &SyntacticError { byte_offset: MAX_NESTING_DEPTH * ("{\"\":".length() as int64), json_pointer: strings::repeat("/", MAX_NESTING_DEPTH) as Pointer, err: err_max_depth }
        t.run("ObjectsInvalid/SingleValue", function(t: &testing::T) {
            dec.s.reset(max_objects, nil)
            check_read_value(t, 0, want_err)
        })
        t.run("ObjectsInvalid/TokenThenValue", function(t: &testing::T) {
            dec.s.reset(max_objects, nil)
            check_read_token(t, '{', nil)
            check_read_token(t, '"', nil)
            check_read_value(t, 0, want_err)
        })
        t.run("ObjectsInvalid/AllTokens", function(t: &testing::T) {
            dec.s.reset(max_objects, nil)
            for _ in 0..<MAX_NESTING_DEPTH {
                check_read_token(t, '{', nil)
                check_read_token(t, '"', nil)
            }
            check_read_token(t, 0, want_err)
        })
    })
    t.run("Encoder", function(mutable t: &testing::T) {
        let mutable enc = Encoder {}
        let check_write_token = function(mutable t: &testing::T, tok: Token, want_err: Error) {
            t.helper()
            {
                let err = enc.write_token(tok)
                if not equal_error(err, want_err) {
                    t.fatalf("Encoder.WriteToken = %v, want %v", err, want_err)
                }
            }
        }
        let check_write_value = function(mutable t: &testing::T, val: Value, want_err: Error) {
            t.helper()
            {
                let err = enc.write_value(val)
                if not equal_error(err, want_err) {
                    t.fatalf("Encoder.WriteValue = %v, want %v", err, want_err)
                }
            }
        }
        let mutable want_err = &SyntacticError { byte_offset: MAX_NESTING_DEPTH, json_pointer: strings::repeat("/0", MAX_NESTING_DEPTH) as Pointer, err: err_max_depth }
        t.run("Arrays/SingleValue", function(t: &testing::T) {
            enc.s.reset(enc.s.encode_buffer.buf[..<0], nil)
            check_write_value(t, max_arrays, want_err)
            check_write_value(t, trim_array(max_arrays), nil)
        })
        t.run("Arrays/TokenThenValue", function(t: &testing::T) {
            enc.s.reset(enc.s.encode_buffer.buf[..<0], nil)
            check_write_token(t, begin_array, nil)
            check_write_value(t, trim_array(max_arrays), want_err)
            check_write_value(t, trim_array(trim_array(max_arrays)), nil)
            check_write_token(t, end_array, nil)
        })
        t.run("Arrays/AllTokens", function(t: &testing::T) {
            enc.s.reset(enc.s.encode_buffer.buf[..<0], nil)
            for _ in 0..<MAX_NESTING_DEPTH {
                check_write_token(t, begin_array, nil)
            }
            check_write_token(t, begin_array, want_err)
            for _ in 0..<MAX_NESTING_DEPTH {
                check_write_token(t, end_array, nil)
            }
        })
        want_err = &SyntacticError { byte_offset: MAX_NESTING_DEPTH * ("{\"\":".length() as int64), json_pointer: strings::repeat("/", MAX_NESTING_DEPTH) as Pointer, err: err_max_depth }
        t.run("Objects/SingleValue", function(t: &testing::T) {
            enc.s.reset(enc.s.encode_buffer.buf[..<0], nil)
            check_write_value(t, max_objects, want_err)
            check_write_value(t, trim_object(max_objects), nil)
        })
        t.run("Objects/TokenThenValue", function(t: &testing::T) {
            enc.s.reset(enc.s.encode_buffer.buf[..<0], nil)
            check_write_token(t, begin_object, nil)
            check_write_token(t, string_val(""), nil)
            check_write_value(t, trim_object(max_objects), want_err)
            check_write_value(t, trim_object(trim_object(max_objects)), nil)
            check_write_token(t, end_object, nil)
        })
        t.run("Objects/AllTokens", function(t: &testing::T) {
            enc.s.reset(enc.s.encode_buffer.buf[..<0], nil)
            for _ in 0..<MAX_NESTING_DEPTH - 1 {
                check_write_token(t, begin_object, nil)
                check_write_token(t, string_val(""), nil)
            }
            check_write_token(t, begin_object, nil)
            check_write_token(t, string_val(""), nil)
            check_write_token(t, begin_object, want_err)
            check_write_token(t, string_val(""), nil)
            for _ in 0..<MAX_NESTING_DEPTH {
                check_write_token(t, end_object, nil)
            }
        })
    })
}

// FaultyBuffer implements io.Reader and io.Writer.
// It may process fewer bytes than the provided buffer
// and may randomly return an error.
export struct FaultyBuffer {
    export b: [byte],
    export max_bytes: integer,
    export may_error: Error,
    export rand: rand::Source,
}

export function (mutable p: &FaultyBuffer).read(mutable b: [byte]) -> (integer, Error) {
    b = b[..<b[..<p.may_truncate(b.length())].copy_from(p.b)]
    p.b = p.b[b.length()..]
    if p.b.length() == 0 and (b.length() == 0 or p.rand_n(2) == 0) {
        return (b.length(), io::eof)
    }
    return (b.length(), p.may_error_inner())
}

export function (mutable p: &FaultyBuffer).write(b: [byte]) -> (integer, Error) {
    let b2 = b[..<p.may_truncate(b.length())]
    p.b = p.b.extend(b2)
    if b2.length() < b.length() {
        return (b2.length(), io::err_short_write)
    }
    return (b2.length(), p.may_error_inner())
}

// FaultyBuffer.may_truncate may return a value between [0, n].
function (mutable p: &FaultyBuffer).may_truncate(mutable n: integer) -> integer {
    if p.max_bytes > 0 {
        if n > p.max_bytes {
            n = p.max_bytes
        }
        return p.rand_n(n + 1)
    }
    return n
}

// FaultyBuffer.may_error_inner may return a non-nil error.
function (mutable p: &FaultyBuffer).may_error_inner() -> Error {
    if p.may_error != nil and p.rand_n(2) == 0 {
        return p.may_error
    }
    return nil
}

function (mutable p: &FaultyBuffer).rand_n(n: integer) -> integer {
    if p.rand == nil {
        p.rand = rand::new_source(0)
    }
    return (p.rand.int63() % (n as int64)) as integer
}

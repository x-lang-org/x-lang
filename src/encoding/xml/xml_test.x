// Copyright 2009 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// X 0.0.3 — src/encoding/xml/xml_test.x
module xml

import bytes
import fmt
import io
import reflect
import strings
import testing
import unicode.utf8

struct Toks {
    early_eof: boolean `xml:"earlyEOF"`,
    t: [Token] `xml:"t"`,
}

export function (mutable t: &Toks).token() -> (Token, Error) {
    if t.t.length() == 0 {
        return (nil, io::eof)
    }
    let mutable tok: Token = nil
    (tok, t.t) = (t.t[0], t.t[1..])
    if t.early_eof and t.t.length() == 0 {
        return (tok, io::eof)
    }
    return (tok, nil)
}

export function test_decode_eof(mutable t: &testing::T) {
    let start = StartElement { name: Name { local: "test" } }
    let tests: [struct { name: string, tokens: [Token], ok: boolean }] = [struct { name: string, tokens: [Token], ok: boolean } { name: "OK", tokens: [start, start.end()], ok: true }, struct { name: string, tokens: [Token], ok: boolean } { name: "Malformed", tokens: [start, StartElement { name: Name { local: "bad" } }, start.end()], ok: false }]
    for tc in tests {
        for eof in (([boolean]) { true, false }) {
            let name = fmt::sprintf("%s/earlyEOF=%v", tc.name, eof)
            t.run(name, function(mutable t: &testing::T) {
                let mutable d = new_token_decoder(&Toks { early_eof: eof, t: tc.tokens })
                let err = d.decode(&struct { export xml_name: Name `xml:"test"` } {})
                if tc.ok and err != nil {
                    t.fatalf("d.Decode: expected nil error, got %v", err)
                }
                {
                    let (_, ok) = try_as<&SyntaxError>(err)
                    if not tc.ok and not ok {
                        t.errorf("d.Decode: expected syntax error, got %v", err)
                    }
                }
            })
        }
    }
}

struct ToksNil {
    return_eof: boolean `xml:"returnEOF"`,
    t: [Token] `xml:"t"`,
}

export function (mutable t: &ToksNil).token() -> (Token, Error) {
    if t.t.length() == 0 {
        if not t.return_eof {
            t.return_eof = true
            return (nil, nil)
        }
        return (nil, io::eof)
    }
    let mutable tok: Token = nil
    (tok, t.t) = (t.t[0], t.t[1..])
    return (tok, nil)
}

export function test_decode_nil_token(mutable t: &testing::T) {
    for strict in (([boolean]) { true, false }) {
        let name = fmt::sprintf("Strict=%v", strict)
        t.run(name, function(mutable t: &testing::T) {
            let start = StartElement { name: Name { local: "test" } }
            let bad = StartElement { name: Name { local: "bad" } }
            let mutable d = new_token_decoder(&ToksNil { t: [start, bad, start.end()] })
            d.strict = strict
            let err = d.decode(&struct { export xml_name: Name `xml:"test"` } {})
            {
                let (_, ok) = try_as<&SyntaxError>(err)
                if not ok {
                    t.errorf("d.Decode: expected syntax error, got %v", err)
                }
            }
        })
    }
}

const TEST_INPUT = "\n<?xml version=\"1.0\" encoding=\"UTF-8\"?>\n<!DOCTYPE html PUBLIC \"-//W3C//DTD XHTML 1.0 Transitional//EN\"\n  \"http://www.w3.org/TR/xhtml1/DTD/xhtml1-transitional.dtd\">\n<body xmlns:foo=\"ns1\" xmlns=\"ns2\" xmlns:tag=\"ns3\" " + "\r\n\t" + "  >\n  <hello lang=\"en\">World &lt;&gt;&apos;&quot; &#x767d;&#40300;翔</hello>\n  <query>&何; &is-it;</query>\n  <goodbye />\n  <outer foo:attr=\"value\" xmlns:tag=\"ns4\">\n    <inner/>\n  </outer>\n  <tag:name>\n    <![CDATA[Some text here.]]>\n  </tag:name>\n</body><!-- missing final newline -->"

let test_entity: {string: string} = { "何": "What", "is-it": "is it?" }

let raw_tokens: [Token] = [
    "\n" as CharData,
    ProcInst { target: "xml", inst: "version=\"1.0\" encoding=\"UTF-8\"" as [byte] },
    "\n" as CharData,
    "DOCTYPE html PUBLIC \"-//W3C//DTD XHTML 1.0 Transitional//EN\"\n  \"http://www.w3.org/TR/xhtml1/DTD/xhtml1-transitional.dtd\"" as Directive,
    "\n" as CharData,
    StartElement { name: Name { space: "", local: "body" }, attr: [Attr { name: Name { space: "xmlns", local: "foo" }, value: "ns1" }, Attr { name: Name { space: "", local: "xmlns" }, value: "ns2" }, Attr { name: Name { space: "xmlns", local: "tag" }, value: "ns3" }] },
    "\n  " as CharData,
    StartElement { name: Name { space: "", local: "hello" }, attr: [Attr { name: Name { space: "", local: "lang" }, value: "en" }] },
    "World <>'\" 白鵬翔" as CharData,
    EndElement { name: Name { space: "", local: "hello" } }, "\n  " as CharData,
    StartElement { name: Name { space: "", local: "query" }, attr: ([Attr])::with_length(0) },
    "What is it?" as CharData, EndElement { name: Name { space: "", local: "query" } },
    "\n  " as CharData,
    StartElement { name: Name { space: "", local: "goodbye" }, attr: ([Attr])::with_length(0) },
    EndElement { name: Name { space: "", local: "goodbye" } }, "\n  " as CharData,
    StartElement { name: Name { space: "", local: "outer" }, attr: [Attr { name: Name { space: "foo", local: "attr" }, value: "value" }, Attr { name: Name { space: "xmlns", local: "tag" }, value: "ns4" }] },
    "\n    " as CharData,
    StartElement { name: Name { space: "", local: "inner" }, attr: ([Attr])::with_length(0) },
    EndElement { name: Name { space: "", local: "inner" } }, "\n  " as CharData,
    EndElement { name: Name { space: "", local: "outer" } }, "\n  " as CharData,
    StartElement { name: Name { space: "tag", local: "name" }, attr: ([Attr])::with_length(0) },
    "\n    " as CharData, "Some text here." as CharData, "\n  " as CharData,
    EndElement { name: Name { space: "tag", local: "name" } }, "\n" as CharData,
    EndElement { name: Name { space: "", local: "body" } }, " missing final newline " as Comment
]

let cooked_tokens: [Token] = [
    "\n" as CharData,
    ProcInst { target: "xml", inst: "version=\"1.0\" encoding=\"UTF-8\"" as [byte] },
    "\n" as CharData,
    "DOCTYPE html PUBLIC \"-//W3C//DTD XHTML 1.0 Transitional//EN\"\n  \"http://www.w3.org/TR/xhtml1/DTD/xhtml1-transitional.dtd\"" as Directive,
    "\n" as CharData,
    StartElement { name: Name { space: "ns2", local: "body" }, attr: [Attr { name: Name { space: "xmlns", local: "foo" }, value: "ns1" }, Attr { name: Name { space: "", local: "xmlns" }, value: "ns2" }, Attr { name: Name { space: "xmlns", local: "tag" }, value: "ns3" }] },
    "\n  " as CharData,
    StartElement { name: Name { space: "ns2", local: "hello" }, attr: [Attr { name: Name { space: "", local: "lang" }, value: "en" }] },
    "World <>'\" 白鵬翔" as CharData,
    EndElement { name: Name { space: "ns2", local: "hello" } }, "\n  " as CharData,
    StartElement { name: Name { space: "ns2", local: "query" }, attr: ([Attr])::with_length(0) },
    "What is it?" as CharData, EndElement { name: Name { space: "ns2", local: "query" } },
    "\n  " as CharData,
    StartElement { name: Name { space: "ns2", local: "goodbye" }, attr: ([Attr])::with_length(0) },
    EndElement { name: Name { space: "ns2", local: "goodbye" } }, "\n  " as CharData,
    StartElement { name: Name { space: "ns2", local: "outer" }, attr: [Attr { name: Name { space: "ns1", local: "attr" }, value: "value" }, Attr { name: Name { space: "xmlns", local: "tag" }, value: "ns4" }] },
    "\n    " as CharData,
    StartElement { name: Name { space: "ns2", local: "inner" }, attr: ([Attr])::with_length(0) },
    EndElement { name: Name { space: "ns2", local: "inner" } }, "\n  " as CharData,
    EndElement { name: Name { space: "ns2", local: "outer" } }, "\n  " as CharData,
    StartElement { name: Name { space: "ns3", local: "name" }, attr: ([Attr])::with_length(0) },
    "\n    " as CharData, "Some text here." as CharData, "\n  " as CharData,
    EndElement { name: Name { space: "ns3", local: "name" } }, "\n" as CharData,
    EndElement { name: Name { space: "ns2", local: "body" } },
    " missing final newline " as Comment
]

const TEST_INPUT_ALT_ENCODING = "\n<?xml version=\"1.0\" encoding=\"x-testing-uppercase\"?>\n<TAG>VALUE</TAG>"

let raw_tokens_alt_encoding: [Token] = [
    "\n" as CharData,
    ProcInst { target: "xml", inst: "version=\"1.0\" encoding=\"x-testing-uppercase\"" as [byte] },
    "\n" as CharData,
    StartElement { name: Name { space: "", local: "tag" }, attr: ([Attr])::with_length(0) },
    "value" as CharData, EndElement { name: Name { space: "", local: "tag" } }
]

let xml_input = [
    "<", "<t", "<t ", "<t/", "<!", "<!-", "<!--", "<!--c-", "<!--c--", "<!d", "<t></",
    "<t></t", "<?", "<?p", "<t a", "<t a=", "<t a='", "<t a=''", "<t/><![", "<t/><![C",
    "<t/><![CDATA[d", "<t/><![CDATA[d]", "<t/><![CDATA[d]]", "<>", "<t/a", "<0 />", "<?0 >",
    "</0>", "<t 0=''>", "<t a='&'>", "<t a='<'>", "<t>&nbspc;</t>", "<t a>", "<t a=>",
    "<t a=v>", "<t></e>", "<t></>", "<t></t!", "<t>cdata]]></t>"
]

export function test_raw_token(t: &testing::T) {
    let mutable d = new_decoder(strings::new_reader(TEST_INPUT))
    d.entity = test_entity
    test_raw_token_inner(t, d, TEST_INPUT, raw_tokens)
}

const NON_STRICT_INPUT = "\n<tag>non&entity</tag>\n<tag>&unknown;entity</tag>\n<tag>&#123</tag>\n<tag>&#zzz;</tag>\n<tag>&なまえ3;</tag>\n<tag>&lt-gt;</tag>\n<tag>&;</tag>\n<tag>&0a;</tag>\n"

let non_strict_tokens: [Token] = [
    "\n" as CharData,
    StartElement { name: Name { space: "", local: "tag" }, attr: ([Attr])::with_length(0) },
    "non&entity" as CharData, EndElement { name: Name { space: "", local: "tag" } },
    "\n" as CharData,
    StartElement { name: Name { space: "", local: "tag" }, attr: ([Attr])::with_length(0) },
    "&unknown;entity" as CharData, EndElement { name: Name { space: "", local: "tag" } },
    "\n" as CharData,
    StartElement { name: Name { space: "", local: "tag" }, attr: ([Attr])::with_length(0) },
    "&#123" as CharData, EndElement { name: Name { space: "", local: "tag" } },
    "\n" as CharData,
    StartElement { name: Name { space: "", local: "tag" }, attr: ([Attr])::with_length(0) },
    "&#zzz;" as CharData, EndElement { name: Name { space: "", local: "tag" } },
    "\n" as CharData,
    StartElement { name: Name { space: "", local: "tag" }, attr: ([Attr])::with_length(0) },
    "&なまえ3;" as CharData, EndElement { name: Name { space: "", local: "tag" } },
    "\n" as CharData,
    StartElement { name: Name { space: "", local: "tag" }, attr: ([Attr])::with_length(0) },
    "&lt-gt;" as CharData, EndElement { name: Name { space: "", local: "tag" } },
    "\n" as CharData,
    StartElement { name: Name { space: "", local: "tag" }, attr: ([Attr])::with_length(0) },
    "&;" as CharData, EndElement { name: Name { space: "", local: "tag" } }, "\n" as CharData,
    StartElement { name: Name { space: "", local: "tag" }, attr: ([Attr])::with_length(0) },
    "&0a;" as CharData, EndElement { name: Name { space: "", local: "tag" } }, "\n" as CharData
]

export function test_non_strict_raw_token(t: &testing::T) {
    let mutable d = new_decoder(strings::new_reader(NON_STRICT_INPUT))
    d.strict = false
    test_raw_token_inner(t, d, NON_STRICT_INPUT, non_strict_tokens)
}

struct DownCaser {
    t: &testing::T `xml:"t"`,
    r: io::ByteReader `xml:"r"`,
}

export function (d: &DownCaser).read_byte() -> (byte, Error) {
    let mutable c: byte = 0
    let mutable err: Error = nil
    (c, err) = d.r.read_byte()
    if c >= 'A' and c <= 'Z' {
        c += 'a' - 'A'
    }
    return (c, err)
}

export function (mutable d: &DownCaser).read(p: [byte]) -> (integer, Error) {
    d.t.fatalf("unexpected Read call on downCaser reader")
    panic("unreachable")
}

export function test_raw_token_alt_encoding(mutable t: &testing::T) {
    let mutable d = new_decoder(strings::new_reader(TEST_INPUT_ALT_ENCODING))
    d.charset_reader = function(charset: string, input: io::Reader) -> (io::Reader, Error) {
        if charset != "x-testing-uppercase" {
            t.fatalf("unexpected charset %q", charset)
        }
        return (&DownCaser { t: t, r: assert_as<io::ByteReader>(input) }, nil)
    }
    test_raw_token_inner(t, d, TEST_INPUT_ALT_ENCODING, raw_tokens_alt_encoding)
}

export function test_raw_token_alt_encoding_no_converter(mutable t: &testing::T) {
    let mutable d = new_decoder(strings::new_reader(TEST_INPUT_ALT_ENCODING))
    let (mutable token, mutable err) = d.raw_token()
    if token == nil {
        t.fatalf("expected a token on first RawToken call")
    }
    if err != nil {
        t.fatal(err)
    }
    (token, err) = d.raw_token()
    if token != nil {
        t.errorf("expected a nil token; got %#v", token)
    }
    if err == nil {
        t.fatalf("expected an error on second RawToken call")
    }
    const ENCODING = "x-testing-uppercase"
    if not strings::contains(err.error(), ENCODING) {
        t.errorf("expected error to contain %q; got error: %v", ENCODING, err)
    }
}

function test_raw_token_inner(mutable t: &testing::T, mutable d: &Decoder, raw: string, raw_tokens: [Token]) {
    let mutable last_end = 0 as int64
    for (i, want) in raw_tokens {
        let start = d.input_offset()
        let (have, err) = d.raw_token()
        let end = d.input_offset()
        if err != nil {
            t.fatalf("token %d: unexpected error: %s", i, err)
        }
        if not reflect::deep_equal(have, want) {
            let mutable shave: string = ""
            let mutable swant: string = ""
            {
                let (_, ok) = try_as<CharData>(have)
                if ok {
                    shave = fmt::sprintf("CharData(%q)", have)
                } else {
                    shave = fmt::sprintf("%#v", have)
                }
            }
            {
                let (_, ok) = try_as<CharData>(want)
                if ok {
                    swant = fmt::sprintf("CharData(%q)", want)
                } else {
                    swant = fmt::sprintf("%#v", want)
                }
            }
            t.errorf("token %d = %s, want %s", i, shave, swant)
        }
        when {
            start < last_end => {
                t.errorf("token %d: position [%d,%d) for %T is before previous token", i, start, end, have)
            }
            start >= end => {
                if start == end and end == last_end {
                    break
                }
                t.errorf("token %d: position [%d,%d) for %T is empty", i, start, end, have)
            }
            end > (raw.length() as int64) => {
                t.errorf("token %d: position [%d,%d) for %T extends beyond input", i, start, end, have)
            }
            _ => {
                let text = raw[start..<end]
                if strings::contains_any(text, "<>") and (not strings::has_prefix(text, "<") or not strings::has_suffix(text, ">")) {
                    t.errorf("token %d: misaligned raw token %#q for %T", i, text, have)
                }
            }
        }
        last_end = end
    }
}

let nested_directives_input = "\n<!DOCTYPE [<!ENTITY rdf \"http://www.w3.org/1999/02/22-rdf-syntax-ns#\">]>\n<!DOCTYPE [<!ENTITY xlt \">\">]>\n<!DOCTYPE [<!ENTITY xlt \"<\">]>\n<!DOCTYPE [<!ENTITY xlt '>'>]>\n<!DOCTYPE [<!ENTITY xlt '<'>]>\n<!DOCTYPE [<!ENTITY xlt '\">'>]>\n<!DOCTYPE [<!ENTITY xlt \"'<\">]>\n"

let nested_directives_tokens: [Token] = [
    "\n" as CharData,
    "DOCTYPE [<!ENTITY rdf \"http://www.w3.org/1999/02/22-rdf-syntax-ns#\">]" as Directive,
    "\n" as CharData, "DOCTYPE [<!ENTITY xlt \">\">]" as Directive, "\n" as CharData,
    "DOCTYPE [<!ENTITY xlt \"<\">]" as Directive, "\n" as CharData,
    "DOCTYPE [<!ENTITY xlt '>'>]" as Directive, "\n" as CharData,
    "DOCTYPE [<!ENTITY xlt '<'>]" as Directive, "\n" as CharData,
    "DOCTYPE [<!ENTITY xlt '\">'>]" as Directive, "\n" as CharData,
    "DOCTYPE [<!ENTITY xlt \"'<\">]" as Directive, "\n" as CharData
]

export function test_nested_directives(mutable t: &testing::T) {
    let mutable d = new_decoder(strings::new_reader(nested_directives_input))
    for (i, want) in nested_directives_tokens {
        let (have, err) = d.token()
        if err != nil {
            t.fatalf("token %d: unexpected error: %s", i, err)
        }
        if not reflect::deep_equal(have, want) {
            t.errorf("token %d = %#v want %#v", i, have, want)
        }
    }
}

export function test_token(mutable t: &testing::T) {
    let mutable d = new_decoder(strings::new_reader(TEST_INPUT))
    d.entity = test_entity
    for (i, want) in cooked_tokens {
        let (have, err) = d.token()
        if err != nil {
            t.fatalf("token %d: unexpected error: %s", i, err)
        }
        if not reflect::deep_equal(have, want) {
            t.errorf("token %d = %#v want %#v", i, have, want)
        }
    }
}

export function test_syntax(mutable t: &testing::T) {
    for i in 0..<xml_input.length() {
        let mutable d = new_decoder(strings::new_reader(xml_input[i]))
        let mutable err: Error = nil
        {
            (_, err) = d.token()
            while err == nil {
                (_, err) = d.token()
            }
        }
        {
            let (_, ok) = try_as<&SyntaxError>(err)
            if not ok {
                t.fatalf("xmlInput \"%s\": expected SyntaxError not received", xml_input[i])
            }
        }
    }
}

export function test_input_line_pos(mutable t: &testing::T) {
    let test_input = "<root>\n<?pi\n ?>  <elt\natt\n=\n\"val\">\n<![CDATA[\n]]><!--\n\n--></elt>\n</root>"
    let line_pos: [[integer]] = [[1, 7], [2, 1], [3, 4], [3, 6], [6, 7], [7, 1], [8, 4], [10, 4], [10, 10], [11, 1], [11, 8]]
    let mutable dec = new_decoder(strings::new_reader(test_input))
    for want in line_pos {
        {
            let (_, err) = dec.token()
            if err != nil {
                t.errorf("Unexpected error: %v", err)
                continue
            }
        }
        let (got_line, got_col) = dec.input_pos()
        if got_line != want[0] or got_col != want[1] {
            t.errorf("dec.InputPos() = %d,%d, want %d,%d", got_line, got_col, want[0], want[1])
        }
    }
}

struct AllScalars {
    export true1: boolean `xml:"True1"`,
    export true2: boolean `xml:"True2"`,
    export false1: boolean `xml:"False1"`,
    export false2: boolean `xml:"False2"`,
    export int: integer `xml:"Int"`,
    export int8: int8 `xml:"Int8"`,
    export int16: int16 `xml:"Int16"`,
    export int32: int32 `xml:"Int32"`,
    export int64: int64 `xml:"Int64"`,
    export uint: integer `xml:"Uint"`,
    export uint8: uint8 `xml:"Uint8"`,
    export uint16: uint16 `xml:"Uint16"`,
    export uint32: uint32 `xml:"Uint32"`,
    export uint64: uint64 `xml:"Uint64"`,
    export uintptr: uintptr `xml:"Uintptr"`,
    export float32: float32 `xml:"Float32"`,
    export float64: float `xml:"Float64"`,
    export string: string `xml:"String"`,
    export ptr_string: &string `xml:"PtrString"`,
}

let all = AllScalars {
    true1: true,
    true2: true,
    false1: false,
    false2: false,
    int: 1,
    int8: -2,
    int16: 3,
    int32: -4,
    int64: 5,
    uint: 6,
    uint8: 7,
    uint16: 8,
    uint32: 9,
    uint64: 10,
    uintptr: 11,
    float32: 13.0,
    float64: 14.0,
    string: "15",
    ptr_string: &sixteen,
}

let mutable sixteen = "16"

const TEST_SCALARS_INPUT = "<allscalars>\n\t<True1>true</True1>\n\t<True2>1</True2>\n\t<False1>false</False1>\n\t<False2>0</False2>\n\t<Int>1</Int>\n\t<Int8>-2</Int8>\n\t<Int16>3</Int16>\n\t<Int32>-4</Int32>\n\t<Int64>5</Int64>\n\t<Uint>6</Uint>\n\t<Uint8>7</Uint8>\n\t<Uint16>8</Uint16>\n\t<Uint32>9</Uint32>\n\t<Uint64>10</Uint64>\n\t<Uintptr>11</Uintptr>\n\t<Float>12.0</Float>\n\t<Float32>13.0</Float32>\n\t<Float64>14.0</Float64>\n\t<String>15</String>\n\t<PtrString>16</PtrString>\n</allscalars>"

export function test_all_scalars(mutable t: &testing::T) {
    let mutable a = AllScalars {}
    let err = unmarshal(TEST_SCALARS_INPUT as [byte], &a)
    if err != nil {
        t.fatal(err)
    }
    if not reflect::deep_equal(a, all) {
        t.errorf("have %+v want %+v", a, all)
    }
}

struct Item {
    export field_a: string `xml:"FieldA"`,
}

export function test_issue68387(mutable t: &testing::T) {
    let data = "<item b=']]>'/>"
    let mutable dec = new_decoder(strings::new_reader(data))
    let mutable tok1: Token = nil
    let mutable tok2: Token = nil
    let mutable tok3: Token = nil
    let mutable err: Error = nil
    {
        (tok1, err) = dec.raw_token()
        if err != nil {
            t.fatalf("RawToken() failed: %v", err)
        }
    }
    {
        (tok2, err) = dec.raw_token()
        if err != nil {
            t.fatalf("RawToken() failed: %v", err)
        }
    }
    {
        (tok3, err) = dec.raw_token()
        if err != io::eof or tok3 != nil {
            t.fatalf("Missed EOF")
        }
    }
    let s = StartElement { name: Name { space: "", local: "item" }, attr: [Attr { name: Name { space: "", local: "b" }, value: "]]>" }] }
    if not reflect::deep_equal(assert_as<StartElement>(tok1), s) {
        t.error("Wrong start element")
    }
    let e = EndElement { name: Name { space: "", local: "item" } }
    if assert_as<EndElement>(tok2) != e {
        t.error("Wrong end element")
    }
}

export function test_issue569(mutable t: &testing::T) {
    let data = "<item><FieldA>abcd</FieldA></item>"
    let mutable i = Item {}
    let err = unmarshal(data as [byte], &i)
    if err != nil or i.field_a != "abcd" {
        t.fatal("Expecting abcd")
    }
}

export function test_unquoted_attrs(mutable t: &testing::T) {
    let data = "<tag attr=azAZ09:-_\t>"
    let mutable d = new_decoder(strings::new_reader(data))
    d.strict = false
    let (token, err) = d.token()
    {
        let (_, ok) = try_as<&SyntaxError>(err)
        if ok {
            t.errorf("Unexpected error: %v", err)
        }
    }
    if (assert_as<StartElement>(token)).name.local != "tag" {
        t.errorf("Unexpected tag name: %v", (assert_as<StartElement>(token)).name.local)
    }
    let attr = (assert_as<StartElement>(token)).attr[0]
    if attr.value != "azAZ09:-_" {
        t.errorf("Unexpected attribute value: %v", attr.value)
    }
    if attr.name.local != "attr" {
        t.errorf("Unexpected attribute name: %v", attr.name.local)
    }
}

export function test_valueless_attrs(mutable t: &testing::T) {
    let tests: [[string; 3]] = [([string; 3]) { "<p nowrap>", "p", "nowrap" }, ([string; 3]) { "<p nowrap >", "p", "nowrap" }, ([string; 3]) { "<input checked/>", "input", "checked" }, ([string; 3]) { "<input checked />", "input", "checked" }]
    for test in tests {
        let mutable d = new_decoder(strings::new_reader(test[0]))
        d.strict = false
        let (token, err) = d.token()
        {
            let (_, ok) = try_as<&SyntaxError>(err)
            if ok {
                t.errorf("Unexpected error: %v", err)
            }
        }
        if (assert_as<StartElement>(token)).name.local != test[1] {
            t.errorf("Unexpected tag name: %v", (assert_as<StartElement>(token)).name.local)
        }
        let attr = (assert_as<StartElement>(token)).attr[0]
        if attr.value != test[2] {
            t.errorf("Unexpected attribute value: %v", attr.value)
        }
        if attr.name.local != test[2] {
            t.errorf("Unexpected attribute name: %v", attr.name.local)
        }
    }
}

export function test_copy_token_char_data(mutable t: &testing::T) {
    let mutable data = "same data" as [byte]
    let tok1: Token = data as CharData
    let tok2 = copy_token(tok1)
    if not reflect::deep_equal(tok1, tok2) {
        t.error("CopyToken(CharData) != CharData")
    }
    data[1] = 'o'
    if reflect::deep_equal(tok1, tok2) {
        t.error("CopyToken(CharData) uses same buffer.")
    }
}

export function test_copy_token_start_element(mutable t: &testing::T) {
    let elt = StartElement { name: Name { space: "", local: "hello" }, attr: [Attr { name: Name { space: "", local: "lang" }, value: "en" }] }
    let tok1: Token = elt
    let tok2 = copy_token(tok1)
    if (assert_as<StartElement>(tok1)).attr[0].value != "en" {
        t.error("CopyToken overwrote Attr[0]")
    }
    if not reflect::deep_equal(tok1, tok2) {
        t.error("CopyToken(StartElement) != StartElement")
    }
    (assert_as<StartElement>(tok1)).attr[0] = Attr { name: Name { space: "", local: "lang" }, value: "de" }
    if reflect::deep_equal(tok1, tok2) {
        t.error("CopyToken(CharData) uses same buffer.")
    }
}

export function test_copy_token_comment(mutable t: &testing::T) {
    let mutable data = "<!-- some comment -->" as [byte]
    let tok1: Token = data as Comment
    let tok2 = copy_token(tok1)
    if not reflect::deep_equal(tok1, tok2) {
        t.error("CopyToken(Comment) != Comment")
    }
    data[1] = 'o'
    if reflect::deep_equal(tok1, tok2) {
        t.error("CopyToken(Comment) uses same buffer.")
    }
}

export function test_syntax_error_line_num(mutable t: &testing::T) {
    let test_input = "<P>Foo<P>\n\n<P>Bar</>\n"
    let mutable d = new_decoder(strings::new_reader(test_input))
    let mutable err: Error = nil
    {
        (_, err) = d.token()
        while err == nil {
            (_, err) = d.token()
        }
    }
    let (synerr, ok) = try_as<&SyntaxError>(err)
    if not ok {
        t.error("Expected SyntaxError.")
    }
    if synerr.line != 3 {
        t.error("SyntaxError didn't have correct line number.")
    }
}

export function test_trailing_raw_token(mutable t: &testing::T) {
    let input = "<FOO></FOO>  "
    let mutable d = new_decoder(strings::new_reader(input))
    let mutable err: Error = nil
    {
        (_, err) = d.raw_token()
        while err == nil {
            (_, err) = d.raw_token()
        }
    }
    if err != io::eof {
        t.fatalf("d.RawToken() = _, %v, want _, io.EOF", err)
    }
}

export function test_trailing_token(mutable t: &testing::T) {
    let input = "<FOO></FOO>  "
    let mutable d = new_decoder(strings::new_reader(input))
    let mutable err: Error = nil
    {
        (_, err) = d.token()
        while err == nil {
            (_, err) = d.token()
        }
    }
    if err != io::eof {
        t.fatalf("d.Token() = _, %v, want _, io.EOF", err)
    }
}

export function test_entity_inside_cdata(mutable t: &testing::T) {
    let input = "<test><![CDATA[ &val=foo ]]></test>"
    let mutable d = new_decoder(strings::new_reader(input))
    let mutable err: Error = nil
    {
        (_, err) = d.token()
        while err == nil {
            (_, err) = d.token()
        }
    }
    if err != io::eof {
        t.fatalf("d.Token() = _, %v, want _, io.EOF", err)
    }
}

let character_tests: [struct { in: string, err: string }] = [
    struct { in: string, err: string } { in: "\x12<doc/>", err: "illegal character code U+0012" },
    struct { in: string, err: string } { in: "<?xml version=\"1.0\"?>\x0b<doc/>", err: "illegal character code U+000B" },
    struct { in: string, err: string } { in: "\xef\xbf\xbe<doc/>", err: "illegal character code U+FFFE" },
    struct { in: string, err: string } { in: "<?xml version=\"1.0\"?><doc>\r\n<hiya/>\x07<toots/></doc>", err: "illegal character code U+0007" },
    struct { in: string, err: string } { in: "<?xml version=\"1.0\"?><doc \x12='value'>what's up</doc>", err: "expected attribute name in element" },
    struct { in: string, err: string } { in: "<doc>&abc\x01;</doc>", err: "invalid character entity &abc (no semicolon)" },
    struct { in: string, err: string } { in: "<doc>&\x01;</doc>", err: "invalid character entity & (no semicolon)" },
    struct { in: string, err: string } { in: "<doc>&\xef\xbf\xbe;</doc>", err: "invalid character entity &\uFFFE;" },
    struct { in: string, err: string } { in: "<doc>&hello;</doc>", err: "invalid character entity &hello;" }
]

export function test_disallowed_characters(mutable t: &testing::T) {
    for (i, tt) in character_tests {
        let mutable d = new_decoder(strings::new_reader(tt.in))
        let mutable err: Error = nil
        while err == nil {
            (_, err) = d.token()
        }
        let (synerr, ok) = try_as<&SyntaxError>(err)
        if not ok {
            t.fatalf("input %d d.Token() = _, %v, want _, *SyntaxError", i, err)
        }
        if synerr.msg != tt.err {
            t.fatalf("input %d synerr.Msg wrong: want %q, got %q", i, tt.err, synerr.msg)
        }
    }
}

export function test_is_in_character_range(mutable t: &testing::T) {
    let invalid: [character] = [utf8::MAX_RUNE + 1, 0xD800, 0xDFFF, -1]
    for r in invalid {
        if is_in_character_range(r) {
            t.errorf("rune %U considered valid", r)
        }
    }
}

let proc_inst_tests: [struct { input: string, expect: [string; 2] }] = [
    struct { input: string, expect: [string; 2] } { input: "version=\"1.0\" encoding=\"utf-8\"", expect: ([string; 2]) { "1.0", "utf-8" } },
    struct { input: string, expect: [string; 2] } { input: "version=\"1.0\" encoding='utf-8'", expect: ([string; 2]) { "1.0", "utf-8" } },
    struct { input: string, expect: [string; 2] } { input: "version=\"1.0\" encoding='utf-8' ", expect: ([string; 2]) { "1.0", "utf-8" } },
    struct { input: string, expect: [string; 2] } { input: "version=\"1.0\" encoding=utf-8", expect: ([string; 2]) { "1.0", "" } },
    struct { input: string, expect: [string; 2] } { input: "encoding=\"FOO\" ", expect: ([string; 2]) { "", "FOO" } },
    struct { input: string, expect: [string; 2] } { input: "version=2.0 version=\"1.0\" encoding=utf-7 encoding='utf-8'", expect: ([string; 2]) { "1.0", "utf-8" } },
    struct { input: string, expect: [string; 2] } { input: "version= encoding=", expect: ([string; 2]) { "", "" } },
    struct { input: string, expect: [string; 2] } { input: "encoding=\"version=1.0\"", expect: ([string; 2]) { "", "version=1.0" } },
    struct { input: string, expect: [string; 2] } { input: "", expect: ([string; 2]) { "", "" } },
    struct { input: string, expect: [string; 2] } { input: "encoding=\"version='1.0'\"", expect: ([string; 2]) { "1.0", "version='1.0'" } },
    struct { input: string, expect: [string; 2] } { input: "version=\"encoding='utf-8'\"", expect: ([string; 2]) { "encoding='utf-8'", "utf-8" } }
]

export function test_proc_inst_encoding(mutable t: &testing::T) {
    for test in proc_inst_tests {
        {
            let got = proc_inst("version", test.input)
            if got != test.expect[0] {
                t.errorf("procInst(version, %q) = %q; want %q", test.input, got, test.expect[0])
            }
        }
        {
            let got = proc_inst("encoding", test.input)
            if got != test.expect[1] {
                t.errorf("procInst(encoding, %q) = %q; want %q", test.input, got, test.expect[1])
            }
        }
    }
}

let directives_with_comments_input = "\n<!DOCTYPE [<!-- a comment --><!ENTITY rdf \"http://www.w3.org/1999/02/22-rdf-syntax-ns#\">]>\n<!DOCTYPE [<!ENTITY go \"Golang\"><!-- a comment-->]>\n<!DOCTYPE <!-> <!> <!----> <!-->--> <!--->--> [<!ENTITY go \"Golang\"><!-- a comment-->]>\n"

let directives_with_comments_tokens: [Token] = [
    "\n" as CharData,
    "DOCTYPE [ <!ENTITY rdf \"http://www.w3.org/1999/02/22-rdf-syntax-ns#\">]" as Directive,
    "\n" as CharData, "DOCTYPE [<!ENTITY go \"Golang\"> ]" as Directive, "\n" as CharData,
    "DOCTYPE <!-> <!>       [<!ENTITY go \"Golang\"> ]" as Directive, "\n" as CharData
]

export function test_directives_with_comments(mutable t: &testing::T) {
    let mutable d = new_decoder(strings::new_reader(directives_with_comments_input))
    for (i, want) in directives_with_comments_tokens {
        let (have, err) = d.token()
        if err != nil {
            t.fatalf("token %d: unexpected error: %s", i, err)
        }
        if not reflect::deep_equal(have, want) {
            t.errorf("token %d = %#v want %#v", i, have, want)
        }
    }
}

// Writer whose Write method always returns an error.
struct ErrWriter {}

export function (ErrWriter).write(p: [byte]) -> (integer, Error) {
    return (0, fmt::errorf("unwritable"))
}

export function test_escape_text_io_errors(mutable t: &testing::T) {
    let expect_err = "unwritable"
    let err = escape_text(ErrWriter {}, ['A'])
    if err == nil or err.error() != expect_err {
        t.errorf("have %v, want %v", err, expect_err)
    }
}

export function test_escape_text_invalid_char(mutable t: &testing::T) {
    let input = "A \x00 terminated string." as [byte]
    let expected = "A \uFFFD terminated string."
    let mutable buff = &strings::Builder {}
    {
        let err = escape_text(buff, input)
        if err != nil {
            t.fatalf("have %v, want nil", err)
        }
    }
    let text = buff.string()
    if text != expected {
        t.errorf("have %v, want %v", text, expected)
    }
}

export function test_issue5880(mutable t: &testing::T) {
    type T = [byte]
    let (data, err) = marshal(T { 192, 168, 0, 1 })
    if err != nil {
        t.errorf("Marshal error: %v", err)
    }
    if not utf8::valid(data) {
        t.errorf("Marshal generated invalid UTF-8: %x", data)
    }
}

export function test_issue8535(mutable t: &testing::T) {
    struct ExampleConflict {
        export xml_name: Name `xml:"example"`,
        export link: string `xml:"link"`,
        export atom_link: string `xml:"http://www.w3.org/2005/Atom link"`,
    }
    let test_case = "<example>\n\t\t\t<title>Example</title>\n\t\t\t<link>http://example.com/default</link> <!-- not assigned -->\n\t\t\t<link>http://example.com/home</link> <!-- not assigned -->\n\t\t\t<ns:link xmlns:ns=\"http://www.w3.org/2005/Atom\">http://example.com/ns</ns:link>\n\t\t</example>"
    let mutable dest = ExampleConflict {}
    let mutable d = new_decoder(strings::new_reader(test_case))
    {
        let err = d.decode(&dest)
        if err != nil {
            t.fatal(err)
        }
    }
}

export function test_encode_xmlns(mutable t: &testing::T) {
    let test_cases: [struct { f: () -> ([byte], Error), want: string, ok: boolean }] = [struct { f: () -> ([byte], Error), want: string, ok: boolean } { f: encode_xmlns1, want: "<Test xmlns=\"http://example.com/ns\"><Body>hello world</Body></Test>", ok: true }, struct { f: () -> ([byte], Error), want: string, ok: boolean } { f: encode_xmlns2, want: "<Test><body xmlns=\"http://example.com/ns\">hello world</body></Test>", ok: true }, struct { f: () -> ([byte], Error), want: string, ok: boolean } { f: encode_xmlns3, want: "<Test xmlns=\"http://example.com/ns\"><Body>hello world</Body></Test>", ok: true }, struct { f: () -> ([byte], Error), want: string, ok: boolean } { f: encode_xmlns4, want: "<Test xmlns=\"http://example.com/ns\"><Body>hello world</Body></Test>", ok: false }]
    for (i, tc) in test_cases {
        {
            let (b, err) = tc.f()
            if err == nil {
                {
                    let got = b as string
                    let want = tc.want
                    if got != want {
                        t.errorf("%d: got %s, want %s \n", i, got, want)
                    }
                }
            } else {
                t.errorf("%d: marshal failed with %s", i, err)
            }
        }
    }
}

function encode_xmlns1() -> ([byte], Error) {
    struct T {
        export xml_name: Name `xml:"Test"`,
        export ns: string `xml:"xmlns,attr"`,
        export body: string `xml:"Body"`,
    }
    let s = &T { ns: "http://example.com/ns", body: "hello world" }
    return marshal(s)
}

function encode_xmlns2() -> ([byte], Error) {
    struct Test {
        export body: string `xml:"http://example.com/ns body"`,
    }
    let s = &Test { body: "hello world" }
    return marshal(s)
}

function encode_xmlns3() -> ([byte], Error) {
    struct Test {
        export xml_name: Name `xml:"http://example.com/ns Test"`,
        export body: string `xml:"Body"`,
    }
    let s = &Test { body: "hello world" }
    return marshal(s)
}

function encode_xmlns4() -> ([byte], Error) {
    struct Test {
        export ns: string `xml:"xmlns,attr"`,
        export body: string `xml:"Body"`,
    }
    let s = &Test { ns: "http://example.com/ns", body: "hello world" }
    return marshal(s)
}

export function test_issue11405(mutable t: &testing::T) {
    let test_cases = ["<root>", "<root><foo>", "<root><foo></foo>"]
    for tc in test_cases {
        let mutable d = new_decoder(strings::new_reader(tc))
        let mutable err: Error = nil
        loop {
            (_, err) = d.token()
            if err != nil {
                break
            }
        }
        {
            let (_, ok) = try_as<&SyntaxError>(err)
            if not ok {
                t.errorf("%s: Token: Got error %v, want SyntaxError", tc, err)
            }
        }
    }
}

export function test_issue12417(mutable t: &testing::T) {
    let test_cases: [struct { s: string, ok: boolean }] = [struct { s: string, ok: boolean } { s: "<?xml encoding=\"UtF-8\" version=\"1.0\"?><root/>", ok: true }, struct { s: string, ok: boolean } { s: "<?xml encoding=\"UTF-8\" version=\"1.0\"?><root/>", ok: true }, struct { s: string, ok: boolean } { s: "<?xml encoding=\"utf-8\" version=\"1.0\"?><root/>", ok: true }, struct { s: string, ok: boolean } { s: "<?xml encoding=\"uuu-9\" version=\"1.0\"?><root/>", ok: false }]
    for tc in test_cases {
        let mutable d = new_decoder(strings::new_reader(tc.s))
        let mutable err: Error = nil
        loop {
            (_, err) = d.token()
            if err != nil {
                if err == io::eof {
                    err = nil
                }
                break
            }
        }
        if err != nil and tc.ok {
            t.errorf("%q: Encoding charset: expected no error, got %s", tc.s, err)
            continue
        }
        if err == nil and not tc.ok {
            t.errorf("%q: Encoding charset: expected error, got nil", tc.s)
        }
    }
}

export function test_issue7113(mutable t: &testing::T) {
    struct C {
        export xml_name: Name `xml:""`,
    }
    struct D {
        export xml_name: Name `xml:"d"`,
    }
    struct A {
        export xml_name: Name `xml:""`,
        export c: C `xml:"C"`,
        export d: D,
    }
    let mutable a = A {}
    let struct_space = "b"
    let xml_test = "<A xmlns=\"" + struct_space + "\"><C xmlns=\"\"></C><d></d></A>"
    t.log(xml_test)
    let mutable err = unmarshal(xml_test as [byte], &a)
    if err != nil {
        t.fatal(err)
    }
    if a.xml_name.space != struct_space {
        t.errorf("overidding with empty namespace: unmarshaling, got %s, want %s\n", a.xml_name.space, struct_space)
    }
    if a.c.xml_name.space.length() != 0 {
        t.fatalf("overidding with empty namespace: unmarshaling, got %s, want empty\n", a.c.xml_name.space)
    }
    let mutable b: [byte] = nil
    (b, err) = marshal(&a)
    if err != nil {
        t.fatal(err)
    }
    if a.c.xml_name.space.length() != 0 {
        t.errorf("overidding with empty namespace: marshaling, got %s in C tag which should be empty\n", a.c.xml_name.space)
    }
    if b as string != xml_test {
        t.fatalf("overidding with empty namespace: marshaling, got %s, want %s\n", b, xml_test)
    }
    let mutable c = A {}
    err = unmarshal(b, &c)
    if err != nil {
        t.fatalf("second Unmarshal failed: %s", err)
    }
    if c.xml_name.space != "b" {
        t.errorf("overidding with empty namespace: after marshaling & unmarshaling, XML name space: got %s, want %s\n", a.xml_name.space, struct_space)
    }
    if c.c.xml_name.space.length() != 0 {
        t.errorf("overidding with empty namespace: after marshaling & unmarshaling, got %s, want empty\n", a.c.xml_name.space)
    }
}

export function test_issue20396(mutable t: &testing::T) {
    let attr_error = "XML syntax error on line 1: expected attribute name in element" as UnmarshalError
    let test_cases: [struct { s: string, want_err: Error }] = [
        struct { s: string, want_err: Error } { s: "<a:te:st xmlns:a=\"abcd\"/>", want_err: "XML syntax error on line 1: expected element name after <" as UnmarshalError },
        struct { s: string, want_err: Error } { s: "<a:te=st xmlns:a=\"abcd\"/>", want_err: attr_error },
        struct { s: string, want_err: Error } { s: "<a:te&st xmlns:a=\"abcd\"/>", want_err: attr_error },
        struct { s: string, want_err: Error } { s: "<a:test xmlns:a=\"abcd\"/>", want_err: nil },
        struct { s: string, want_err: Error } { s: "<a:te:st xmlns:a=\"abcd\">1</a:te:st>", want_err: "XML syntax error on line 1: expected element name after <" as UnmarshalError },
        struct { s: string, want_err: Error } { s: "<a:te=st xmlns:a=\"abcd\">1</a:te=st>", want_err: attr_error },
        struct { s: string, want_err: Error } { s: "<a:te&st xmlns:a=\"abcd\">1</a:te&st>", want_err: attr_error },
        struct { s: string, want_err: Error } { s: "<a:test xmlns:a=\"abcd\">1</a:test>", want_err: nil }
    ]
    let mutable dest: string = ""
    for tc in test_cases {
        {
            let got = unmarshal(tc.s as [byte], &dest)
            let want = tc.want_err
            if got != want {
                if got == nil {
                    t.errorf("%s: Unexpected success, want %v", tc.s, want)
                } else if want == nil {
                    t.errorf("%s: Unexpected error, got %v", tc.s, got)
                } else if got.error() != want.error() {
                    t.errorf("%s: got %v, want %v", tc.s, got, want)
                }
            }
        }
    }
}

export function test_issue20685(mutable t: &testing::T) {
    let test_cases: [struct { s: string, ok: boolean }] = [
        struct { s: string, ok: boolean } { s: "<x:book xmlns:x=\"abcd\" xmlns:y=\"abcd\"><unclosetag>one</x:book>", ok: false },
        struct { s: string, ok: boolean } { s: "<x:book xmlns:x=\"abcd\" xmlns:y=\"abcd\">one</x:book>", ok: true },
        struct { s: string, ok: boolean } { s: "<x:book xmlns:x=\"abcd\" xmlns:y=\"abcd\">one</y:book>", ok: false },
        struct { s: string, ok: boolean } { s: "<x:book xmlns:y=\"abcd\" xmlns:x=\"abcd\">one</y:book>", ok: false },
        struct { s: string, ok: boolean } { s: "<x:book xmlns:x=\"abcd\">one</y:book>", ok: false },
        struct { s: string, ok: boolean } { s: "<x:book>one</y:book>", ok: false },
        struct { s: string, ok: boolean } { s: "<xbook>one</ybook>", ok: false }
    ]
    for tc in test_cases {
        let mutable d = new_decoder(strings::new_reader(tc.s))
        let mutable err: Error = nil
        loop {
            (_, err) = d.token()
            if err != nil {
                if err == io::eof {
                    err = nil
                }
                break
            }
        }
        if err != nil and tc.ok {
            t.errorf("%q: Closing tag with namespace : expected no error, got %s", tc.s, err)
            continue
        }
        if err == nil and not tc.ok {
            t.errorf("%q: Closing tag with namespace : expected error, got nil", tc.s)
        }
    }
}

function token_map(mapping: (Token) -> Token) -> (TokenReader) -> TokenReader {
    return function(src: TokenReader) -> TokenReader {
        return Mapper { t: src, f: mapping }
    }
}

struct Mapper {
    t: TokenReader `xml:"t"`,
    f: (Token) -> Token `xml:"f"`,
}

export function (m: Mapper).token() -> (Token, Error) {
    let (tok, err) = m.t.token()
    if err != nil {
        return (nil, err)
    }
    return (m.f(tok), nil)
}

export function test_new_token_decoder_idempotent(mutable t: &testing::T) {
    let d = new_decoder(strings::new_reader("<br>"))
    let d2 = new_token_decoder(d)
    if d != d2 {
        t.error("NewTokenDecoder did not detect underlying Decoder")
    }
}

export function test_wrap_decoder(mutable t: &testing::T) {
    let mutable d = new_decoder(strings::new_reader("<quote>[Re-enter Clown with a letter, and FABIAN]</quote>"))
    let m = token_map(function(t: Token) -> Token {
        when t is {
            StartElement as tok => {
                if tok.name.local == "quote" {
                    tok.name.local = "blocking"
                    return tok
                }
            }
            EndElement as tok => {
                if tok.name.local == "quote" {
                    tok.name.local = "blocking"
                    return tok
                }
            }
        }
        return t
    })
    d = new_token_decoder(m(d))
    let mutable o = struct { export xml_name: Name `xml:"blocking"`, export chardata: string `xml:",chardata"` } {}
    {
        let err = d.decode(&o)
        if err != nil {
            t.fatal("Got unexpected error while decoding:", err)
        }
    }
    if o.chardata != "[Re-enter Clown with a letter, and FABIAN]" {
        t.fatalf("Got unexpected chardata: `%s`\n", o.chardata)
    }
}

struct TokReader {}

export function (TokReader).token() -> (Token, Error) {
    return (StartElement {}, nil)
}

export struct Failure {}

export function (Failure).unmarshal_xml(_: &Decoder, _: StartElement) -> Error {
    return nil
}

export function test_token_unmarshaler(mutable t: &testing::T) {
    defer function() {
        {
            let r = recover()
            if r != nil {
                t.error("Unexpected panic using custom token unmarshaler")
            }
        }
    }()
    let mutable d = new_token_decoder(TokReader {})
    d.decode(&Failure {})
}

function test_round_trip_inner(mutable t: &testing::T, input: string) {
    let mutable d = new_decoder(strings::new_reader(input))
    let mutable tokens: [Token] = nil
    let mutable buf = bytes::Buffer {}
    let mutable e = new_encoder(&buf)
    loop {
        let (tok, err) = d.token()
        if err == io::eof {
            break
        }
        if err != nil {
            t.fatalf("invalid input: %v", err)
        }
        {
            let err = e.encode_token(tok)
            if err != nil {
                t.fatalf("failed to re-encode input: %v", err)
            }
        }
        tokens = tokens.appending(copy_token(tok))
    }
    {
        let err = e.flush()
        if err != nil {
            t.fatal(err)
        }
    }
    d = new_decoder(&buf)
    loop {
        let (tok, err) = d.token()
        if err == io::eof {
            break
        }
        if err != nil {
            t.fatalf("failed to decode output: %v", err)
        }
        if tokens.length() == 0 {
            t.fatalf("unexpected token: %#v", tok)
        }
        let a = tokens[0]
        let b = tok
        if not reflect::deep_equal(a, b) {
            t.fatalf("token mismatch: %#v vs %#v", a, b)
        }
        tokens = tokens[1..]
    }
    if tokens.length() > 0 {
        t.fatalf("lost tokens: %#v", tokens)
    }
}

export function test_round_trip(mutable t: &testing::T) {
    let tests: {string: string} = { "trailing colon": "<foo abc:=\"x\"></foo>", "comments in directives": "<!ENTITY x<!<!-- c1 [ \" -->--x --> > <e></e> <!DOCTYPE xxx [ x<!-- c2 \" -->--x ]>" }
    for (name, input) in tests {
        t.run(name, function(t: &testing::T) {
            test_round_trip_inner(t, input)
        })
    }
}

export function test_parse_errors(mutable t: &testing::T) {
    let with_default_header = function(s: string) -> string {
        return "<?xml version=\"1.0\" encoding=\"UTF-8\"?>" + s
    }
    let tests: [struct { src: string, err: string }] = [
        struct { src: string, err: string } { src: with_default_header("</foo>"), err: "unexpected end element </foo>" },
        struct { src: string, err: string } { src: with_default_header("<x:foo></y:foo>"), err: "element <foo> in space x closed by </foo> in space y" },
        struct { src: string, err: string } { src: with_default_header("<? not ok ?>"), err: "expected target name after <?" },
        struct { src: string, err: string } { src: with_default_header("<!- not ok -->"), err: "invalid sequence <!- not part of <!--" },
        struct { src: string, err: string } { src: with_default_header("<!-? not ok -->"), err: "invalid sequence <!- not part of <!--" },
        struct { src: string, err: string } { src: with_default_header("<![not ok]>"), err: "invalid <![ sequence" },
        struct { src: string, err: string } { src: with_default_header("<zzz:foo xmlns:zzz=\"http://example.com\"><bar>baz</bar></foo>"), err: "element <foo> in space zzz closed by </foo> in space \"\"" },
        struct { src: string, err: string } { src: with_default_header("\xf1"), err: "invalid UTF-8" },
        struct { src: string, err: string } { src: "<?xml version=\"1.1\" encoding=\"UTF-8\"?>", err: "unsupported version \"1.1\"; only version 1.0 is supported" },
        struct { src: string, err: string } { src: with_default_header("<?ok?>"), err: "" },
        struct { src: string, err: string } { src: with_default_header("<?ok version=\"ok\"?>"), err: "" }
    ]
    for test in tests {
        let mutable d = new_decoder(strings::new_reader(test.src))
        let mutable err: Error = nil
        loop {
            (_, err) = d.token()
            if err != nil {
                break
            }
        }
        if test.err == "" {
            if err != io::eof {
                t.errorf("parse %s: have %q error, expected none", test.src, err)
            }
            continue
        }
        if err == io::eof {
            t.errorf("parse %s: unexpected EOF", test.src)
            continue
        }
        if not strings::contains(err.error(), test.err) {
            t.errorf("parse %s: can't find %q error substring\nerror: %q", test.src, test.err, err)
            continue
        }
    }
}

const TEST_INPUT_HTML_AUTO_CLOSE = "<?xml version=\"1.0\" encoding=\"UTF-8\"?>\n<br>\n<br/><br/>\n<br><br>\n<br></br>\n<BR>\n<BR/><BR/>\n<Br></Br>\n<BR><span id=\"test\">abc</span><br/><br/>"

export function benchmark_html_auto_close(mutable b: &testing::B) {
    b.run_parallel(function(mutable p: &testing::PB) {
        while p.next() {
            let mutable d = new_decoder(strings::new_reader(TEST_INPUT_HTML_AUTO_CLOSE))
            d.strict = false
            d.auto_close = html_auto_close
            d.entity = html_entity
            loop {
                let (_, err) = d.token()
                if err != nil {
                    if err == io::eof {
                        break
                    }
                    b.fatalf("unexpected error: %v", err)
                }
            }
        }
    })
}

export function test_html_auto_close(mutable t: &testing::T) {
    let want_tokens: [Token] = [
        ProcInst { target: "xml", inst: "version=\"1.0\" encoding=\"UTF-8\"" as [byte] },
        "\n" as CharData,
        StartElement { name: Name { space: "", local: "br" }, attr: ([Attr])::with_length(0) },
        EndElement { name: Name { space: "", local: "br" } }, "\n" as CharData,
        StartElement { name: Name { space: "", local: "br" }, attr: ([Attr])::with_length(0) },
        EndElement { name: Name { space: "", local: "br" } },
        StartElement { name: Name { space: "", local: "br" }, attr: ([Attr])::with_length(0) },
        EndElement { name: Name { space: "", local: "br" } }, "\n" as CharData,
        StartElement { name: Name { space: "", local: "br" }, attr: ([Attr])::with_length(0) },
        EndElement { name: Name { space: "", local: "br" } },
        StartElement { name: Name { space: "", local: "br" }, attr: ([Attr])::with_length(0) },
        EndElement { name: Name { space: "", local: "br" } }, "\n" as CharData,
        StartElement { name: Name { space: "", local: "br" }, attr: ([Attr])::with_length(0) },
        EndElement { name: Name { space: "", local: "br" } }, "\n" as CharData,
        StartElement { name: Name { space: "", local: "BR" }, attr: ([Attr])::with_length(0) },
        EndElement { name: Name { space: "", local: "BR" } }, "\n" as CharData,
        StartElement { name: Name { space: "", local: "BR" }, attr: ([Attr])::with_length(0) },
        EndElement { name: Name { space: "", local: "BR" } },
        StartElement { name: Name { space: "", local: "BR" }, attr: ([Attr])::with_length(0) },
        EndElement { name: Name { space: "", local: "BR" } }, "\n" as CharData,
        StartElement { name: Name { space: "", local: "Br" }, attr: ([Attr])::with_length(0) },
        EndElement { name: Name { space: "", local: "Br" } }, "\n" as CharData,
        StartElement { name: Name { space: "", local: "BR" }, attr: ([Attr])::with_length(0) },
        EndElement { name: Name { space: "", local: "BR" } },
        StartElement { name: Name { space: "", local: "span" }, attr: [Attr { name: Name { space: "", local: "id" }, value: "test" }] },
        "abc" as CharData, EndElement { name: Name { space: "", local: "span" } },
        StartElement { name: Name { space: "", local: "br" }, attr: ([Attr])::with_length(0) },
        EndElement { name: Name { space: "", local: "br" } },
        StartElement { name: Name { space: "", local: "br" }, attr: ([Attr])::with_length(0) },
        EndElement { name: Name { space: "", local: "br" } }
    ]
    let mutable d = new_decoder(strings::new_reader(TEST_INPUT_HTML_AUTO_CLOSE))
    d.strict = false
    d.auto_close = html_auto_close
    d.entity = html_entity
    let mutable have_tokens: [Token] = nil
    loop {
        let (tok, err) = d.token()
        if err != nil {
            if err == io::eof {
                break
            }
            t.fatalf("unexpected error: %v", err)
        }
        have_tokens = have_tokens.appending(copy_token(tok))
    }
    if have_tokens.length() != want_tokens.length() {
        t.errorf("tokens count mismatch: have %d, want %d", have_tokens.length(), want_tokens.length())
    }
    for (i, want) in want_tokens {
        if i >= have_tokens.length() {
            t.errorf("token[%d] expected %#v, have no token", i, want)
        } else {
            let have = have_tokens[i]
            if not reflect::deep_equal(have, want) {
                t.errorf("token[%d] mismatch:\nhave: %#v\nwant: %#v", i, have, want)
            }
        }
    }
}

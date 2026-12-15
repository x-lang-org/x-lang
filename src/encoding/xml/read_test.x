// Copyright 2009 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// X 0.0.3 — src/encoding/xml/read_test.x
module xml

import bytes
import errors
import io
import os
import reflect
import runtime
import strings
import testing
import time

export function test_unmarshal_feed(mutable t: &testing::T) {
    let mutable f = Feed {}
    {
        let err = unmarshal(ATOM_FEED_STRING as [byte], &f)
        if err != nil {
            t.fatalf("Unmarshal: %s", err)
        }
    }
    if not reflect::deep_equal(f, atom_feed) {
        t.fatalf("have %#v\nwant %#v", f, atom_feed)
    }
}

// hget http://codereview.appspot.com/rss/mine/rsc
const ATOM_FEED_STRING = "\n<?xml version=\"1.0\" encoding=\"utf-8\"?>\n<feed xmlns=\"http://www.w3.org/2005/Atom\" xml:lang=\"en-us\" updated=\"2009-10-04T01:35:58+00:00\"><title>Code Review - My issues</title><link href=\"http://codereview.appspot.com/\" rel=\"alternate\"></link><link href=\"http://codereview.appspot.com/rss/mine/rsc\" rel=\"self\"></link><id>http://codereview.appspot.com/</id><author><name>rietveld&lt;&gt;</name></author><entry><title>rietveld: an attempt at pubsubhubbub\n</title><link href=\"http://codereview.appspot.com/126085\" rel=\"alternate\"></link><updated>2009-10-04T01:35:58+00:00</updated><author><name>email-address-removed</name></author><id>urn:md5:134d9179c41f806be79b3a5f7877d19a</id><summary type=\"html\">\n  An attempt at adding pubsubhubbub support to Rietveld.\nhttp://code.google.com/p/pubsubhubbub\nhttp://code.google.com/p/rietveld/issues/detail?id=155\n\nThe server side of the protocol is trivial:\n  1. add a &amp;lt;link rel=&amp;quot;hub&amp;quot; href=&amp;quot;hub-server&amp;quot;&amp;gt; tag to all\n     feeds that will be pubsubhubbubbed.\n  2. every time one of those feeds changes, tell the hub\n     with a simple POST request.\n\nI have tested this by adding debug prints to a local hub\nserver and checking that the server got the right publish\nrequests.\n\nI can&amp;#39;t quite get the server to work, but I think the bug\nis not in my code.  I think that the server expects to be\nable to grab the feed and see the feed&amp;#39;s actual URL in\nthe link rel=&amp;quot;self&amp;quot;, but the default value for that drops\nthe :port from the URL, and I cannot for the life of me\nfigure out how to get the Atom generator deep inside\ndjango not to do that, or even where it is doing that,\nor even what code is running to generate the Atom feed.\n(I thought I knew but I added some assert False statements\nand it kept running!)\n\nIgnoring that particular problem, I would appreciate\nfeedback on the right way to get the two values at\nthe top of feeds.py marked NOTE(rsc).\n\n\n</summary></entry><entry><title>rietveld: correct tab handling\n</title><link href=\"http://codereview.appspot.com/124106\" rel=\"alternate\"></link><updated>2009-10-03T23:02:17+00:00</updated><author><name>email-address-removed</name></author><id>urn:md5:0a2a4f19bb815101f0ba2904aed7c35a</id><summary type=\"html\">\n  This fixes the buggy tab rendering that can be seen at\nhttp://codereview.appspot.com/116075/diff/1/2\n\nThe fundamental problem was that the tab code was\nnot being told what column the text began in, so it\ndidn&amp;#39;t know where to put the tab stops.  Another problem\nwas that some of the code assumed that string byte\noffsets were the same as column offsets, which is only\ntrue if there are no tabs.\n\nIn the process of fixing this, I cleaned up the arguments\nto Fold and ExpandTabs and renamed them Break and\n_ExpandTabs so that I could be sure that I found all the\ncall sites.  I also wanted to verify that ExpandTabs was\nnot being used from outside intra_region_diff.py.\n\n\n</summary></entry></feed> \t   "

export struct Feed {
    export xml_name: Name `xml:"http://www.w3.org/2005/Atom feed"`,
    export title: string `xml:"title"`,
    export id: string `xml:"id"`,
    export link: [Link] `xml:"link"`,
    export updated: time::Time `xml:"updated,attr"`,
    export author: Person `xml:"author"`,
    export entry: [Entry] `xml:"entry"`,
}

export struct Entry {
    export title: string `xml:"title"`,
    export id: string `xml:"id"`,
    export link: [Link] `xml:"link"`,
    export updated: time::Time `xml:"updated"`,
    export author: Person `xml:"author"`,
    export summary: Text `xml:"summary"`,
}

export struct Link {
    export rel: string `xml:"rel,attr,omitempty"`,
    export href: string `xml:"href,attr"`,
}

export struct Person {
    export name: string `xml:"name"`,
    export uri: string `xml:"uri"`,
    export email: string `xml:"email"`,
    export inner_xml: string `xml:",innerxml"`,
}

export struct Text {
    export type: string `xml:"type,attr,omitempty"`,
    export body: string `xml:",chardata"`,
}

let atom_feed = Feed {
    xml_name: Name { space: "http://www.w3.org/2005/Atom", local: "feed" },
    title: "Code Review - My issues",
    link: [Link { rel: "alternate", href: "http://codereview.appspot.com/" }, Link { rel: "self", href: "http://codereview.appspot.com/rss/mine/rsc" }],
    id: "http://codereview.appspot.com/",
    updated: parse_time("2009-10-04T01:35:58+00:00"),
    author: Person { name: "rietveld<>", inner_xml: "<name>rietveld&lt;&gt;</name>" },
    entry: [Entry {
        title: "rietveld: an attempt at pubsubhubbub\n",
        link: [Link { rel: "alternate", href: "http://codereview.appspot.com/126085" }],
        updated: parse_time("2009-10-04T01:35:58+00:00"),
        author: Person { name: "email-address-removed", inner_xml: "<name>email-address-removed</name>" },
        id: "urn:md5:134d9179c41f806be79b3a5f7877d19a",
        summary: Text { type: "html", body: "\n  An attempt at adding pubsubhubbub support to Rietveld.\nhttp://code.google.com/p/pubsubhubbub\nhttp://code.google.com/p/rietveld/issues/detail?id=155\n\nThe server side of the protocol is trivial:\n  1. add a &lt;link rel=&quot;hub&quot; href=&quot;hub-server&quot;&gt; tag to all\n     feeds that will be pubsubhubbubbed.\n  2. every time one of those feeds changes, tell the hub\n     with a simple POST request.\n\nI have tested this by adding debug prints to a local hub\nserver and checking that the server got the right publish\nrequests.\n\nI can&#39;t quite get the server to work, but I think the bug\nis not in my code.  I think that the server expects to be\nable to grab the feed and see the feed&#39;s actual URL in\nthe link rel=&quot;self&quot;, but the default value for that drops\nthe :port from the URL, and I cannot for the life of me\nfigure out how to get the Atom generator deep inside\ndjango not to do that, or even where it is doing that,\nor even what code is running to generate the Atom feed.\n(I thought I knew but I added some assert False statements\nand it kept running!)\n\nIgnoring that particular problem, I would appreciate\nfeedback on the right way to get the two values at\nthe top of feeds.py marked NOTE(rsc).\n\n\n" },
    }, Entry {
        title: "rietveld: correct tab handling\n",
        link: [Link { rel: "alternate", href: "http://codereview.appspot.com/124106" }],
        updated: parse_time("2009-10-03T23:02:17+00:00"),
        author: Person { name: "email-address-removed", inner_xml: "<name>email-address-removed</name>" },
        id: "urn:md5:0a2a4f19bb815101f0ba2904aed7c35a",
        summary: Text { type: "html", body: "\n  This fixes the buggy tab rendering that can be seen at\nhttp://codereview.appspot.com/116075/diff/1/2\n\nThe fundamental problem was that the tab code was\nnot being told what column the text began in, so it\ndidn&#39;t know where to put the tab stops.  Another problem\nwas that some of the code assumed that string byte\noffsets were the same as column offsets, which is only\ntrue if there are no tabs.\n\nIn the process of fixing this, I cleaned up the arguments\nto Fold and ExpandTabs and renamed them Break and\n_ExpandTabs so that I could be sure that I found all the\ncall sites.  I also wanted to verify that ExpandTabs was\nnot being used from outside intra_region_diff.py.\n\n\n" },
    }],
}

const PATH_TEST_STRING = "\n<Result>\n    <Before>1</Before>\n    <Items>\n        <Item1>\n            <Value>A</Value>\n        </Item1>\n        <Item2>\n            <Value>B</Value>\n        </Item2>\n        <Item1>\n            <Value>C</Value>\n            <Value>D</Value>\n        </Item1>\n        <_>\n            <Value>E</Value>\n        </_>\n    </Items>\n    <After>2</After>\n</Result>\n"

export struct PathTestItem {
    export value: string `xml:"Value"`,
}

export struct PathTestA {
    export items: [PathTestItem] `xml:"Items>Item1"`,
    export before: string `xml:"Before"`,
    export after: string `xml:"After"`,
}

export struct PathTestB {
    export other: [PathTestItem] `xml:"Items>Item1"`,
    export before: string `xml:"Before"`,
    export after: string `xml:"After"`,
}

export struct PathTestC {
    export values1: [string] `xml:"Items>Item1>Value"`,
    export values2: [string] `xml:"Items>Item2>Value"`,
    export before: string `xml:"Before"`,
    export after: string `xml:"After"`,
}

export struct PathTestSet {
    export item1: [PathTestItem] `xml:"Item1"`,
}

export struct PathTestD {
    export other: PathTestSet `xml:"Items"`,
    export before: string `xml:"Before"`,
    export after: string `xml:"After"`,
}

export struct PathTestE {
    export underline: string `xml:"Items>_>Value"`,
    export before: string `xml:"Before"`,
    export after: string `xml:"After"`,
}

let path_tests: [any] = [
    &PathTestA { items: [PathTestItem { value: "A" }, PathTestItem { value: "D" }], before: "1", after: "2" },
    &PathTestB { other: [PathTestItem { value: "A" }, PathTestItem { value: "D" }], before: "1", after: "2" },
    &PathTestC { values1: ["A", "C", "D"], values2: ["B"], before: "1", after: "2" },
    &PathTestD { other: PathTestSet { item1: [PathTestItem { value: "A" }, PathTestItem { value: "D" }] }, before: "1", after: "2" },
    &PathTestE { underline: "E", before: "1", after: "2" }
]

export function test_unmarshal_paths(mutable t: &testing::T) {
    for pt in path_tests {
        let v = reflect::new(reflect::type_of(pt).elem()).interface()
        {
            let err = unmarshal(PATH_TEST_STRING as [byte], v)
            if err != nil {
                t.fatalf("Unmarshal: %s", err)
            }
        }
        if not reflect::deep_equal(v, pt) {
            t.fatalf("have %#v\nwant %#v", v, pt)
        }
    }
}

export struct BadPathTestA {
    export first: string `xml:"items>item1"`,
    export other: string `xml:"items>item2"`,
    export second: string `xml:"items"`,
}

export struct BadPathTestB {
    export other: string `xml:"items>item2>value"`,
    export first: string `xml:"items>item1"`,
    export second: string `xml:"items>item1>value"`,
}

export struct BadPathTestC {
    export first: string `xml:"First"`,
    export second: string `xml:"First"`,
}

export struct BadPathTestD {
    export BadPathEmbeddedA,
    export BadPathEmbeddedB,
}

export struct BadPathEmbeddedA {
    export first: string `xml:"First"`,
}

export struct BadPathEmbeddedB {
    export second: string `xml:"First"`,
}

let bad_path_tests: [struct { v: any, e: any }] = [struct { v: any, e: any } { v: &BadPathTestA {}, e: &TagPathError {
    struct: reflect::type_for<BadPathTestA>(),
    field1: "first",
    tag1: "items>item1",
    field2: "second",
    tag2: "items",
} }, struct { v: any, e: any } { v: &BadPathTestB {}, e: &TagPathError {
    struct: reflect::type_for<BadPathTestB>(),
    field1: "first",
    tag1: "items>item1",
    field2: "second",
    tag2: "items>item1>value",
} }, struct { v: any, e: any } { v: &BadPathTestC {}, e: &TagPathError { struct: reflect::type_for<BadPathTestC>(), field1: "first", tag1: "First", field2: "second", tag2: "First" } }, struct { v: any, e: any } { v: &BadPathTestD {}, e: &TagPathError { struct: reflect::type_for<BadPathTestD>(), field1: "first", tag1: "First", field2: "second", tag2: "First" } }]

export function test_unmarshal_bad_paths(mutable t: &testing::T) {
    for tt in bad_path_tests {
        let err = unmarshal(PATH_TEST_STRING as [byte], tt.v)
        if not reflect::deep_equal(err, tt.e) {
            t.fatalf("Unmarshal with %#v didn't fail properly:\nhave %#v,\nwant %#v", tt.v, err, tt.e)
        }
    }
}

export const OK = "OK"

const WITHOUT_NAME_TYPE_DATA = "\n<?xml version=\"1.0\" charset=\"utf-8\"?>\n<Test3 Attr=\"OK\" />"

export struct TestThree {
    export xml_name: Name `xml:"Test3"`,
    export attr: string `xml:"Attr,attr"`,
}

export function test_unmarshal_without_name_type(mutable t: &testing::T) {
    let mutable x = TestThree {}
    {
        let err = unmarshal(WITHOUT_NAME_TYPE_DATA as [byte], &x)
        if err != nil {
            t.fatalf("Unmarshal: %s", err)
        }
    }
    if x.attr != OK {
        t.fatalf("have %v\nwant %v", x.attr, OK)
    }
}

export function test_unmarshal_attr(mutable t: &testing::T) {
    struct ParamVal {
        export int: integer `xml:"int,attr"`,
    }
    struct ParamPtr {
        export int: &integer `xml:"int,attr"`,
    }
    struct ParamStringPtr {
        export int: &string `xml:"int,attr"`,
    }
    let x = "<Param int=\"1\" />" as [byte]
    let p1 = &ParamPtr {}
    {
        let err = unmarshal(x, p1)
        if err != nil {
            t.fatalf("Unmarshal: %s", err)
        }
    }
    if p1.int == nil {
        t.fatalf("Unmarshal failed in to *int field")
    } else if *p1.int != 1 {
        t.fatalf("Unmarshal with %s failed:\nhave %#v,\n want %#v", x, p1.int, 1)
    }
    let p2 = &ParamVal {}
    {
        let err = unmarshal(x, p2)
        if err != nil {
            t.fatalf("Unmarshal: %s", err)
        }
    }
    if p2.int != 1 {
        t.fatalf("Unmarshal with %s failed:\nhave %#v,\n want %#v", x, p2.int, 1)
    }
    let p3 = &ParamStringPtr {}
    {
        let err = unmarshal(x, p3)
        if err != nil {
            t.fatalf("Unmarshal: %s", err)
        }
    }
    if p3.int == nil {
        t.fatalf("Unmarshal failed in to *string field")
    } else if *p3.int != "1" {
        t.fatalf("Unmarshal with %s failed:\nhave %#v,\n want %#v", x, p3.int, 1)
    }
}

export struct Tables {
    export h_table: string `xml:"http://www.w3.org/TR/html4/ table"`,
    export f_table: string `xml:"http://www.w3schools.com/furniture table"`,
}

let tables: [struct { xml: string, tab: Tables, ns: string }] = [
    struct { xml: string, tab: Tables, ns: string } { xml: "<Tables>" + "<table xmlns=\"http://www.w3.org/TR/html4/\">hello</table>" + "<table xmlns=\"http://www.w3schools.com/furniture\">world</table>" + "</Tables>", tab: Tables { h_table: "hello", f_table: "world" } },
    struct { xml: string, tab: Tables, ns: string } { xml: "<Tables>" + "<table xmlns=\"http://www.w3schools.com/furniture\">world</table>" + "<table xmlns=\"http://www.w3.org/TR/html4/\">hello</table>" + "</Tables>", tab: Tables { h_table: "hello", f_table: "world" } },
    struct { xml: string, tab: Tables, ns: string } { xml: "<Tables xmlns:f=\"http://www.w3schools.com/furniture\" xmlns:h=\"http://www.w3.org/TR/html4/\">" + "<f:table>world</f:table>" + "<h:table>hello</h:table>" + "</Tables>", tab: Tables { h_table: "hello", f_table: "world" } },
    struct { xml: string, tab: Tables, ns: string } { xml: "<Tables>" + "<table>bogus</table>" + "</Tables>", tab: Tables {} },
    struct { xml: string, tab: Tables, ns: string } { xml: "<Tables>" + "<table>only</table>" + "</Tables>", tab: Tables { h_table: "only" }, ns: "http://www.w3.org/TR/html4/" },
    struct { xml: string, tab: Tables, ns: string } { xml: "<Tables>" + "<table>only</table>" + "</Tables>", tab: Tables { f_table: "only" }, ns: "http://www.w3schools.com/furniture" },
    struct { xml: string, tab: Tables, ns: string } { xml: "<Tables>" + "<table>only</table>" + "</Tables>", tab: Tables {}, ns: "something else entirely" }
]

export function test_unmarshal_ns(mutable t: &testing::T) {
    for (i, tt) in tables {
        let mutable dst = Tables {}
        let mutable err: Error = nil
        if tt.ns != "" {
            let mutable d = new_decoder(strings::new_reader(tt.xml))
            d.default_space = tt.ns
            err = d.decode(&dst)
        } else {
            err = unmarshal(tt.xml as [byte], &dst)
        }
        if err != nil {
            t.errorf("#%d: Unmarshal: %v", i, err)
            continue
        }
        let want = tt.tab
        if dst != want {
            t.errorf("#%d: dst=%+v, want %+v", i, dst, want)
        }
    }
}

export function test_marshal_ns(mutable t: &testing::T) {
    let mutable dst = Tables { h_table: "hello", f_table: "world" }
    let (data, err) = marshal(&dst)
    if err != nil {
        t.fatalf("Marshal: %v", err)
    }
    let want = "<Tables><table xmlns=\"http://www.w3.org/TR/html4/\">hello</table><table xmlns=\"http://www.w3schools.com/furniture\">world</table></Tables>"
    let str = data as string
    if str != want {
        t.errorf("have: %q\nwant: %q\n", str, want)
    }
}

export struct TableAttrs {
    export t_attr: TAttr `xml:"TAttr"`,
}

export struct TAttr {
    export h_table: string `xml:"http://www.w3.org/TR/html4/ table,attr"`,
    export f_table: string `xml:"http://www.w3schools.com/furniture table,attr"`,
    export lang: string `xml:"http://www.w3.org/XML/1998/namespace lang,attr,omitempty"`,
    export other1: string `xml:"http://golang.org/xml/ other,attr,omitempty"`,
    export other2: string `xml:"http://golang.org/xmlfoo/ other,attr,omitempty"`,
    export other3: string `xml:"http://golang.org/json/ other,attr,omitempty"`,
    export other4: string `xml:"http://golang.org/2/json/ other,attr,omitempty"`,
}

let table_attrs: [struct { xml: string, tab: TableAttrs, ns: string }] = [
    struct { xml: string, tab: TableAttrs, ns: string } { xml: "<TableAttrs xmlns:f=\"http://www.w3schools.com/furniture\" xmlns:h=\"http://www.w3.org/TR/html4/\"><TAttr " + "h:table=\"hello\" f:table=\"world\" " + "/></TableAttrs>", tab: TableAttrs { t_attr: TAttr { h_table: "hello", f_table: "world" } } },
    struct { xml: string, tab: TableAttrs, ns: string } { xml: "<TableAttrs><TAttr xmlns:f=\"http://www.w3schools.com/furniture\" xmlns:h=\"http://www.w3.org/TR/html4/\" " + "h:table=\"hello\" f:table=\"world\" " + "/></TableAttrs>", tab: TableAttrs { t_attr: TAttr { h_table: "hello", f_table: "world" } } },
    struct { xml: string, tab: TableAttrs, ns: string } { xml: "<TableAttrs><TAttr " + "h:table=\"hello\" f:table=\"world\" xmlns:f=\"http://www.w3schools.com/furniture\" xmlns:h=\"http://www.w3.org/TR/html4/\" " + "/></TableAttrs>", tab: TableAttrs { t_attr: TAttr { h_table: "hello", f_table: "world" } } },
    struct { xml: string, tab: TableAttrs, ns: string } { xml: "<TableAttrs xmlns=\"http://www.w3schools.com/furniture\" xmlns:h=\"http://www.w3.org/TR/html4/\"><TAttr " + "h:table=\"hello\" table=\"world\" " + "/></TableAttrs>", tab: TableAttrs { t_attr: TAttr { h_table: "hello", f_table: "" } } },
    struct { xml: string, tab: TableAttrs, ns: string } { xml: "<TableAttrs xmlns:f=\"http://www.w3schools.com/furniture\"><TAttr xmlns=\"http://www.w3.org/TR/html4/\" " + "table=\"hello\" f:table=\"world\" " + "/></TableAttrs>", tab: TableAttrs { t_attr: TAttr { h_table: "", f_table: "world" } } },
    struct { xml: string, tab: TableAttrs, ns: string } { xml: "<TableAttrs><TAttr " + "table=\"bogus\" " + "/></TableAttrs>", tab: TableAttrs {} },
    struct { xml: string, tab: TableAttrs, ns: string } { xml: "<TableAttrs xmlns:h=\"http://www.w3.org/TR/html4/\"><TAttr " + "h:table=\"hello\" table=\"world\" " + "/></TableAttrs>", tab: TableAttrs { t_attr: TAttr { h_table: "hello", f_table: "" } }, ns: "http://www.w3schools.com/furniture" },
    struct { xml: string, tab: TableAttrs, ns: string } { xml: "<TableAttrs xmlns:f=\"http://www.w3schools.com/furniture\"><TAttr " + "table=\"hello\" f:table=\"world\" " + "/></TableAttrs>", tab: TableAttrs { t_attr: TAttr { h_table: "", f_table: "world" } }, ns: "http://www.w3.org/TR/html4/" },
    struct { xml: string, tab: TableAttrs, ns: string } { xml: "<TableAttrs><TAttr " + "table=\"bogus\" " + "/></TableAttrs>", tab: TableAttrs {}, ns: "something else entirely" }
]

export function test_unmarshal_ns_attr(mutable t: &testing::T) {
    for (i, tt) in table_attrs {
        let mutable dst = TableAttrs {}
        let mutable err: Error = nil
        if tt.ns != "" {
            let mutable d = new_decoder(strings::new_reader(tt.xml))
            d.default_space = tt.ns
            err = d.decode(&dst)
        } else {
            err = unmarshal(tt.xml as [byte], &dst)
        }
        if err != nil {
            t.errorf("#%d: Unmarshal: %v", i, err)
            continue
        }
        let want = tt.tab
        if dst != want {
            t.errorf("#%d: dst=%+v, want %+v", i, dst, want)
        }
    }
}

export function test_marshal_ns_attr(mutable t: &testing::T) {
    let mutable src = TableAttrs { t_attr: TAttr {
        h_table: "hello",
        f_table: "world",
        lang: "en_US",
        other1: "other1",
        other2: "other2",
        other3: "other3",
        other4: "other4",
    } }
    let (data, err) = marshal(&src)
    if err != nil {
        t.fatalf("Marshal: %v", err)
    }
    let want = "<TableAttrs><TAttr xmlns:html4=\"http://www.w3.org/TR/html4/\" html4:table=\"hello\" xmlns:furniture=\"http://www.w3schools.com/furniture\" furniture:table=\"world\" xml:lang=\"en_US\" xmlns:_xml=\"http://golang.org/xml/\" _xml:other=\"other1\" xmlns:_xmlfoo=\"http://golang.org/xmlfoo/\" _xmlfoo:other=\"other2\" xmlns:json=\"http://golang.org/json/\" json:other=\"other3\" xmlns:json_1=\"http://golang.org/2/json/\" json_1:other=\"other4\"></TAttr></TableAttrs>"
    let str = data as string
    if str != want {
        t.errorf("Marshal:\nhave: %#q\nwant: %#q\n", str, want)
    }
    let mutable dst = TableAttrs {}
    {
        let err = unmarshal(data, &dst)
        if err != nil {
            t.errorf("Unmarshal: %v", err)
        }
    }
    if dst != src {
        t.errorf("Unmarshal = %q, want %q", dst, src)
    }
}

export struct MyCharData {
    body: string `xml:"body"`,
}

export function (mutable m: &MyCharData).unmarshal_xml(mutable d: &Decoder, start: StartElement) -> Error {
    loop {
        let (t, err) = d.token()
        if err == io::eof {
            break
        }
        if err != nil {
            return err
        }
        {
            let (char, ok) = try_as<CharData>(t)
            if ok {
                m.body += char as string
            }
        }
    }
    return nil
}

export function (m: &MyCharData).unmarshal_xml_attr(attr: Attr) -> Error {
    panic("must not call")
}

export struct MyAttr {
    attr: string `xml:"attr"`,
}

export function (mutable m: &MyAttr).unmarshal_xml_attr(attr: Attr) -> Error {
    m.attr = attr.value
    return nil
}

export struct MyStruct {
    export data: &MyCharData `xml:"Data"`,
    export attr: &MyAttr `xml:"Attr,attr"`,
    export data2: MyCharData `xml:"Data2"`,
    export attr2: MyAttr `xml:"Attr2,attr"`,
}

export function test_unmarshaler(mutable t: &testing::T) {
    let xml = "<?xml version=\"1.0\" encoding=\"utf-8\"?>\n\t\t<MyStruct Attr=\"attr1\" Attr2=\"attr2\">\n\t\t<Data>hello <!-- comment -->world</Data>\n\t\t<Data2>howdy <!-- comment -->world</Data2>\n\t\t</MyStruct>\n\t"
    let mutable m = MyStruct {}
    {
        let err = unmarshal(xml as [byte], &m)
        if err != nil {
            t.fatal(err)
        }
    }
    if m.data == nil or m.attr == nil or m.data.body != "hello world" or m.attr.attr != "attr1" or m.data2.body != "howdy world" or m.attr2.attr != "attr2" {
        t.errorf("m=%#+v\n", m)
    }
}

export struct Pea {
    export cotelydon: string `xml:"Cotelydon"`,
}

export struct Pod {
    export pea: any `xml:"Pea"`,
}

// https://golang.org/issue/6836
export function test_unmarshal_into_interface(mutable t: &testing::T) {
    let mutable pod = &Pod {}
    pod.pea = &Pea {}
    let xml = "<Pod><Pea><Cotelydon>Green stuff</Cotelydon></Pea></Pod>"
    let err = unmarshal(xml as [byte], pod)
    if err != nil {
        t.fatalf("failed to unmarshal %q: %v", xml, err)
    }
    let (pea, ok) = try_as<&Pea>(pod.pea)
    if not ok {
        t.fatalf("unmarshaled into wrong type: have %T want *Pea", pod.pea)
    }
    let have = pea.cotelydon
    let want = "Green stuff"
    if have != want {
        t.errorf("failed to unmarshal into interface, have %q want %q", have, want)
    }
}

export struct X {
    export d: string `xml:",comment"`,
}

// Issue 11112. Unmarshal must reject invalid comments.
export function test_malformed_comment(mutable t: &testing::T) {
    let test_data = ["<X><!-- a---></X>", "<X><!-- -- --></X>", "<X><!-- a--b --></X>", "<X><!------></X>"]
    for (i, test) in test_data {
        let data = test as [byte]
        let v = &X {}
        {
            let err = unmarshal(data, v)
            if err == nil {
                t.errorf("%d: unmarshal should reject invalid comments", i)
            }
        }
    }
}

export struct IXField {
    export five: integer `xml:"five"`,
    export not_inner_xml: [string] `xml:",innerxml"`,
}

// Issue 15600. ",innerxml" on a field that can't hold it.
export function test_invalid_inner_xml_type(mutable t: &testing::T) {
    let v = &IXField {}
    {
        let err = unmarshal("<tag><five>5</five><innertag/></tag>" as [byte], v)
        if err != nil {
            t.errorf("Unmarshal failed: got %v", err)
        }
    }
    if v.five != 5 {
        t.errorf("Five = %v, want 5", v.five)
    }
    if v.not_inner_xml != nil {
        t.errorf("NotInnerXML = %v, want nil", v.not_inner_xml)
    }
}

export struct Child {
    export g: struct { export i: integer } `xml:"G"`,
}

export struct ChildToEmbed {
    export x: boolean `xml:"X"`,
}

export struct Parent {
    export i: integer `xml:"I"`,
    export i_ptr: &integer `xml:"IPtr"`,
    export is: [integer] `xml:"Is"`,
    export i_ptrs: [&integer] `xml:"IPtrs"`,
    export f: float32 `xml:"F"`,
    export f_ptr: &float32 `xml:"FPtr"`,
    export fs: [float32] `xml:"Fs"`,
    export f_ptrs: [&float32] `xml:"FPtrs"`,
    export b: boolean `xml:"B"`,
    export b_ptr: &boolean `xml:"BPtr"`,
    export bs: [boolean] `xml:"Bs"`,
    export b_ptrs: [&boolean] `xml:"BPtrs"`,
    export bytes: [byte] `xml:"Bytes"`,
    export bytes_ptr: &[byte] `xml:"BytesPtr"`,
    export s: string `xml:"S"`,
    export s_ptr: &string `xml:"SPtr"`,
    export ss: [string] `xml:"Ss"`,
    export s_ptrs: [&string] `xml:"SPtrs"`,
    export my_i: MyInt `xml:"MyI"`,
    export child: Child `xml:"Child"`,
    export children: [Child] `xml:"Children"`,
    export child_ptr: &Child `xml:"ChildPtr"`,
    export ChildToEmbed,
}

const EMPTY_XML = "\n<Parent>\n    <I></I>\n    <IPtr></IPtr>\n    <Is></Is>\n    <IPtrs></IPtrs>\n    <F></F>\n    <FPtr></FPtr>\n    <Fs></Fs>\n    <FPtrs></FPtrs>\n    <B></B>\n    <BPtr></BPtr>\n    <Bs></Bs>\n    <BPtrs></BPtrs>\n    <Bytes></Bytes>\n    <BytesPtr></BytesPtr>\n    <S></S>\n    <SPtr></SPtr>\n    <Ss></Ss>\n    <SPtrs></SPtrs>\n    <MyI></MyI>\n    <Child></Child>\n    <Children></Children>\n    <ChildPtr></ChildPtr>\n    <X></X>\n</Parent>\n"

// golang.org/issues/13417
export function test_unmarshal_empty_values(mutable t: &testing::T) {
    let mutable v = &Parent {}
    {
        let err = unmarshal(EMPTY_XML as [byte], v)
        if err != nil {
            t.fatalf("zero: Unmarshal failed: got %v", err)
        }
    }
    let mutable z_bytes = ([byte])::with_length(0)
    let mutable z_int = 0
    let mutable z_str = ""
    let mutable z_float = 0 as float32
    let mutable z_bool = false
    let mutable want = &Parent {
        i_ptr: &z_int,
        is: [z_int],
        i_ptrs: [&z_int],
        f_ptr: &z_float,
        fs: [z_float],
        f_ptrs: [&z_float],
        b_ptr: &z_bool,
        bs: [z_bool],
        b_ptrs: [&z_bool],
        bytes: ([byte])::with_length(0),
        bytes_ptr: &z_bytes,
        s_ptr: &z_str,
        ss: [z_str],
        s_ptrs: [&z_str],
        children: [Child {}],
        child_ptr: &Child {},
        ChildToEmbed: ChildToEmbed {},
    }
    if not reflect::deep_equal(v, want) {
        t.fatalf("zero: Unmarshal:\nhave:  %#+v\nwant: %#+v", v, want)
    }
    let v_bytes0 = "x" as [byte]
    let mutable v_int0 = 1
    let mutable v_str0 = "x"
    let mutable v_float0 = 1 as float32
    let mutable v_bool0 = true
    let mutable v_bytes1 = "x" as [byte]
    let mutable v_int1 = 1
    let mutable v_str1 = "x"
    let mutable v_float1 = 1 as float32
    let mutable v_bool1 = true
    let mutable v_int2 = 1
    let mutable v_str2 = "x"
    let mutable v_float2 = 1 as float32
    let mutable v_bool2 = true
    v = &Parent {
        i: v_int0,
        i_ptr: &v_int1,
        is: [v_int0],
        i_ptrs: [&v_int2],
        f: v_float0,
        f_ptr: &v_float1,
        fs: [v_float0],
        f_ptrs: [&v_float2],
        b: v_bool0,
        b_ptr: &v_bool1,
        bs: [v_bool0],
        b_ptrs: [&v_bool2],
        bytes: v_bytes0,
        bytes_ptr: &v_bytes1,
        s: v_str0,
        s_ptr: &v_str1,
        ss: [v_str0],
        s_ptrs: [&v_str2],
        my_i: v_int0 as MyInt,
        child: Child { g: struct { export i: integer } { i: v_int0 } },
        children: [Child { g: struct { export i: integer } { i: v_int0 } }],
        child_ptr: &Child { g: struct { export i: integer } { i: v_int0 } },
        ChildToEmbed: ChildToEmbed { x: v_bool0 },
    }
    {
        let err = unmarshal(EMPTY_XML as [byte], v)
        if err != nil {
            t.fatalf("populated: Unmarshal failed: got %v", err)
        }
    }
    want = &Parent {
        i_ptr: &z_int,
        is: [v_int0, z_int],
        i_ptrs: [&v_int0, &z_int],
        f_ptr: &z_float,
        fs: [v_float0, z_float],
        f_ptrs: [&v_float0, &z_float],
        b_ptr: &z_bool,
        bs: [v_bool0, z_bool],
        b_ptrs: [&v_bool0, &z_bool],
        bytes: ([byte])::with_length(0),
        bytes_ptr: &z_bytes,
        s_ptr: &z_str,
        ss: [v_str0, z_str],
        s_ptrs: [&v_str0, &z_str],
        child: Child { g: struct { export i: integer } { i: v_int0 } },
        children: [Child { g: struct { export i: integer } { i: v_int0 } }, Child {}],
        child_ptr: &Child { g: struct { export i: integer } { i: v_int0 } },
    }
    if not reflect::deep_equal(v, want) {
        t.fatalf("populated: Unmarshal:\nhave:  %#+v\nwant: %#+v", v, want)
    }
}

export struct WhitespaceValuesParent {
    export b_false: boolean `xml:"BFalse"`,
    export b_true: boolean `xml:"BTrue"`,
    export i: integer `xml:"I"`,
    export i_neg: integer `xml:"INeg"`,
    export i8: int8 `xml:"I8"`,
    export i8_neg: int8 `xml:"I8Neg"`,
    export i16: int16 `xml:"I16"`,
    export i16_neg: int16 `xml:"I16Neg"`,
    export i32: int32 `xml:"I32"`,
    export i32_neg: int32 `xml:"I32Neg"`,
    export i64: int64 `xml:"I64"`,
    export i64_neg: int64 `xml:"I64Neg"`,
    export ui: uint `xml:"UI"`,
    export ui8: uint8 `xml:"UI8"`,
    export ui16: uint16 `xml:"UI16"`,
    export ui32: uint32 `xml:"UI32"`,
    export ui64: uint64 `xml:"UI64"`,
    export f32: float32 `xml:"F32"`,
    export f32_neg: float32 `xml:"F32Neg"`,
    export f64: float `xml:"F64"`,
    export f64_neg: float `xml:"F64Neg"`,
}

const WHITESPACE_VALUES_XML = "\n<WhitespaceValuesParent>\n    <BFalse>   false   </BFalse>\n    <BTrue>   true   </BTrue>\n    <I>   266703   </I>\n    <INeg>   -266703   </INeg>\n    <I8>  112  </I8>\n    <I8Neg>  -112  </I8Neg>\n    <I16>  6703  </I16>\n    <I16Neg>  -6703  </I16Neg>\n    <I32>  266703  </I32>\n    <I32Neg>  -266703  </I32Neg>\n    <I64>  266703  </I64>\n    <I64Neg>  -266703  </I64Neg>\n    <UI>   266703   </UI>\n    <UI8>  112  </UI8>\n    <UI16>  6703  </UI16>\n    <UI32>  266703  </UI32>\n    <UI64>  266703  </UI64>\n    <F32>  266.703  </F32>\n    <F32Neg>  -266.703  </F32Neg>\n    <F64>  266.703  </F64>\n    <F64Neg>  -266.703  </F64Neg>\n</WhitespaceValuesParent>\n"

// golang.org/issues/22146
export function test_unmarshal_whitespace_values(mutable t: &testing::T) {
    let mutable v = WhitespaceValuesParent {}
    {
        let err = unmarshal(WHITESPACE_VALUES_XML as [byte], &v)
        if err != nil {
            t.fatalf("whitespace values: Unmarshal failed: got %v", err)
        }
    }
    let want = WhitespaceValuesParent {
        b_false: false,
        b_true: true,
        i: 266703,
        i_neg: -266703,
        i8: 112,
        i8_neg: -112,
        i16: 6703,
        i16_neg: -6703,
        i32: 266703,
        i32_neg: -266703,
        i64: 266703,
        i64_neg: -266703,
        ui: 266703,
        ui8: 112,
        ui16: 6703,
        ui32: 266703,
        ui64: 266703,
        f32: 266.703,
        f32_neg: -266.703,
        f64: 266.703,
        f64_neg: -266.703,
    }
    if v != want {
        t.fatalf("whitespace values: Unmarshal:\nhave: %#+v\nwant: %#+v", v, want)
    }
}

export struct WhitespaceAttrsParent {
    export b_false: boolean `xml:"BFalse,attr"`,
    export b_true: boolean `xml:"BTrue,attr"`,
    export i: integer `xml:"I,attr"`,
    export i_neg: integer `xml:"INeg,attr"`,
    export i8: int8 `xml:"I8,attr"`,
    export i8_neg: int8 `xml:"I8Neg,attr"`,
    export i16: int16 `xml:"I16,attr"`,
    export i16_neg: int16 `xml:"I16Neg,attr"`,
    export i32: int32 `xml:"I32,attr"`,
    export i32_neg: int32 `xml:"I32Neg,attr"`,
    export i64: int64 `xml:"I64,attr"`,
    export i64_neg: int64 `xml:"I64Neg,attr"`,
    export ui: uint `xml:"UI,attr"`,
    export ui8: uint8 `xml:"UI8,attr"`,
    export ui16: uint16 `xml:"UI16,attr"`,
    export ui32: uint32 `xml:"UI32,attr"`,
    export ui64: uint64 `xml:"UI64,attr"`,
    export f32: float32 `xml:"F32,attr"`,
    export f32_neg: float32 `xml:"F32Neg,attr"`,
    export f64: float `xml:"F64,attr"`,
    export f64_neg: float `xml:"F64Neg,attr"`,
}

const WHITESPACE_ATTRS_XML = "\n<WhitespaceAttrsParent\n    BFalse=\"  false  \"\n    BTrue=\"  true  \"\n    I=\"  266703  \"\n    INeg=\"  -266703  \"\n    I8=\"  112  \"\n    I8Neg=\"  -112  \"\n    I16=\"  6703  \"\n    I16Neg=\"  -6703  \"\n    I32=\"  266703  \"\n    I32Neg=\"  -266703  \"\n    I64=\"  266703  \"\n    I64Neg=\"  -266703  \"\n    UI=\"  266703  \"\n    UI8=\"  112  \"\n    UI16=\"  6703  \"\n    UI32=\"  266703  \"\n    UI64=\"  266703  \"\n    F32=\"  266.703  \"\n    F32Neg=\"  -266.703  \"\n    F64=\"  266.703  \"\n    F64Neg=\"  -266.703  \"\n>\n</WhitespaceAttrsParent>\n"

// golang.org/issues/22146
export function test_unmarshal_whitespace_attrs(mutable t: &testing::T) {
    let mutable v = WhitespaceAttrsParent {}
    {
        let err = unmarshal(WHITESPACE_ATTRS_XML as [byte], &v)
        if err != nil {
            t.fatalf("whitespace attrs: Unmarshal failed: got %v", err)
        }
    }
    let want = WhitespaceAttrsParent {
        b_false: false,
        b_true: true,
        i: 266703,
        i_neg: -266703,
        i8: 112,
        i8_neg: -112,
        i16: 6703,
        i16_neg: -6703,
        i32: 266703,
        i32_neg: -266703,
        i64: 266703,
        i64_neg: -266703,
        ui: 266703,
        ui8: 112,
        ui16: 6703,
        ui32: 266703,
        ui64: 266703,
        f32: 266.703,
        f32_neg: -266.703,
        f64: 266.703,
        f64_neg: -266.703,
    }
    if v != want {
        t.fatalf("whitespace attrs: Unmarshal:\nhave: %#+v\nwant: %#+v", v, want)
    }
}

// golang.org/issues/53350
export function test_unmarshal_into_nil(mutable t: &testing::T) {
    struct T {
        export a: integer `xml:"A"`,
    }
    let nil_pointer: &T = nil
    let err = unmarshal("<T><A>1</A></T>" as [byte], nil_pointer)
    if err == nil {
        t.fatalf("no error in unmarshaling")
    }
}

export function test_cve202228131(mutable t: &testing::T) {
    struct Nested {
        export parent: &Nested `xml:",any"`,
    }
    let mutable n = Nested {}
    let err = unmarshal(bytes::repeat("<a>" as [byte], MAX_UNMARSHAL_DEPTH + 1), &n)
    if err == nil {
        t.fatal("Unmarshal did not fail")
    } else if not errors::is(err, err_unmarshal_depth) {
        t.fatalf("Unmarshal unexpected error: got %q, want %q", err, err_unmarshal_depth)
    }
}

export function test_cve202230633(mutable t: &testing::T) {
    if testing::short() or runtime::GOARCH == "wasm" {
        t.skip("test requires significant memory")
    }
    defer function() {
        let p = recover()
        if p != nil {
            t.fatal("Unmarshal panicked")
        }
    }()
    let mutable example = struct { export things: [string] } {}
    unmarshal(bytes::repeat("<a>" as [byte], 17_000_000), &example)
}

struct RecursiveNode {
    export xml_name: Name,
    export children: [RecursiveNode] `xml:",any"`,
}

export function (mutable n: &RecursiveNode).unmarshal_xml(mutable d: &Decoder, mutable start: StartElement) -> Error {
    type Alias = RecursiveNode
    let mutable a = Alias {}
    {
        let err = d.decode_element(&a, &start)
        if err != nil {
            return err
        }
    }
    *n = a as RecursiveNode
    return nil
}

export function test_decode_element_recursion(mutable t: &testing::T) {
    let builder = os::getenv("GO_BUILDER_NAME")
    if testing::short() or strings::contains(builder, "wazero") {
        t.skip("test requires significant memory")
    }
    let mutable max_depth = MAX_UNMARSHAL_DEPTH
    if runtime::GOARCH == "wasm" {
        max_depth = MAX_UNMARSHAL_DEPTH_WASM
    }
    let tests: [struct { name: string, depth: integer, want_err: Error }] = [struct { name: string, depth: integer, want_err: Error } { name: "below limit", depth: max_depth, want_err: nil }, struct { name: string, depth: integer, want_err: Error } { name: "above limit", depth: max_depth + 1, want_err: err_unmarshal_depth }]
    for tt in tests {
        t.run(tt.name, function(mutable t: &testing::T) {
            let payload = bytes::join([bytes::repeat("<a>" as [byte], tt.depth), bytes::repeat("</a>" as [byte], tt.depth)], nil)
            let mutable n = RecursiveNode {}
            let err = unmarshal(payload, &n)
            if err != tt.want_err {
                t.fatalf("unexpected error: got %v, want %v", err, tt.want_err)
            }
        })
    }
}

struct StandardNode {
    export sub: &StandardNode `xml:"section"`,
    export custom: &CustomUnmarshalerNode `xml:"extension"`,
}

struct CustomUnmarshalerNode {
    export body: StandardNode `xml:"Body"`,
}

export function (mutable e: &CustomUnmarshalerNode).unmarshal_xml(mutable d: &Decoder, mutable start: StartElement) -> Error {
    let mutable body = StandardNode {}
    {
        let err = d.decode_element(&body, &start)
        if err != nil {
            return err
        }
    }
    e.body = body
    return nil
}

export function test_decode_element_depth_bypass(mutable t: &testing::T) {
    let open_sections = strings::repeat("<section>", 5000)
    let close_sections = strings::repeat("</section>", 5000)
    let mutable buf = bytes::Buffer {}
    for _ in 0..<3 {
        buf.write_string(open_sections)
        buf.write_string("<extension>")
    }
    for _ in 0..<3 {
        buf.write_string("</extension>")
        buf.write_string(close_sections)
    }
    let mutable node = StandardNode {}
    let err = unmarshal(buf.bytes(), &node)
    if err != err_unmarshal_depth {
        t.fatalf("Unexpected error: got %q want %q", err, err_unmarshal_depth)
    }
}

struct ManualNode {
    export child: &ManualNode `xml:"Child"`,
}

export function (mutable m: &ManualNode).unmarshal_xml(mutable d: &Decoder, start: StartElement) -> Error {
    loop {
        let (tok, err) = d.token()
        if err != nil {
            return err
        }
        when tok is {
            StartElement as t => {
                let mutable child = ManualNode {}
                {
                    let err = d.decode_element(&child, &t)
                    if err != nil {
                        return err
                    }
                }
                m.child = &child
            }
            EndElement => {
                return nil
            }
        }
    }
}

export function test_recursive_unmarshal_interface_depth(mutable t: &testing::T) {
    let depth = MAX_UNMARSHAL_DEPTH + 1
    let payload = bytes::join([bytes::repeat("<a>" as [byte], depth), bytes::repeat("</a>" as [byte], depth)], nil)
    let mutable node = ManualNode {}
    let err = unmarshal(payload, &node)
    if err != err_unmarshal_depth {
        t.fatalf("Unexpected error: got %q want %q", err, err_unmarshal_depth)
    }
}

struct RawTokenNode {}

export function (r: &RawTokenNode).unmarshal_xml(mutable d: &Decoder, start: StartElement) -> Error {
    let (_, err) = d.raw_token()
    return err
}

export function test_unmarshal_xml_raw_token(mutable t: &testing::T) {
    let mutable node = RawTokenNode {}
    let err = unmarshal("<a></a>" as [byte], &node)
    if err != err_raw_token {
        t.fatalf("UnmarshalXML calling RawToken: got error %v, want %v", err, err_raw_token)
    }
}

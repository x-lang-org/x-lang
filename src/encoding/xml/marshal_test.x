// Copyright 2011 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// X 0.0.2 — src/encoding/xml/marshal_test.x
module xml

import bytes
import errors
import fmt
import io
import reflect
import strconv
import strings
import sync
import testing
import time

export type DriveType = integer

export const HYPER_DRIVE: DriveType = 0

export const IMPROBABILITY_DRIVE: DriveType = 1

export struct Passenger {
    export name: [string] `xml:"name"`,
    export weight: float32 `xml:"weight"`,
}

export struct Ship {
    export xml_name: struct {} `xml:"spaceship"`,
    export name: string `xml:"name,attr"`,
    export pilot: string `xml:"pilot,attr"`,
    export drive: DriveType `xml:"drive"`,
    export age: uint `xml:"age"`,
    export passenger: [&Passenger] `xml:"passenger"`,
    secret: string `xml:"secret"`,
}

export type NamedType = string

export struct Port {
    export xml_name: struct {} `xml:"port"`,
    export type: string `xml:"type,attr,omitempty"`,
    export comment: string `xml:",comment"`,
    export number: string `xml:",chardata"`,
}

export struct Domain {
    export xml_name: struct {} `xml:"domain"`,
    export country: string `xml:"Country,attr,omitempty"`,
    export name: [byte] `xml:",chardata"`,
    export comment: [byte] `xml:",comment"`,
}

export struct Book {
    export xml_name: struct {} `xml:"book"`,
    export title: string `xml:",chardata"`,
}

export struct Event {
    export xml_name: struct {} `xml:"event"`,
    export year: integer `xml:",chardata"`,
}

export struct Movie {
    export xml_name: struct {} `xml:"movie"`,
    export length: uint `xml:",chardata"`,
}

export struct Pi {
    export xml_name: struct {} `xml:"pi"`,
    export approximation: float32 `xml:",chardata"`,
}

export struct Universe {
    export xml_name: struct {} `xml:"universe"`,
    export visible: float `xml:",chardata"`,
}

export struct Particle {
    export xml_name: struct {} `xml:"particle"`,
    export has_mass: boolean `xml:",chardata"`,
}

export struct Departure {
    export xml_name: struct {} `xml:"departure"`,
    export when: time::Time `xml:",chardata"`,
}

export struct SecretAgent {
    export xml_name: struct {} `xml:"agent"`,
    export handle: string `xml:"handle,attr"`,
    export identity: string `xml:"Identity"`,
    export obfuscate: string `xml:",innerxml"`,
}

export struct NestedItems {
    export xml_name: struct {} `xml:"result"`,
    export items: [string] `xml:"Items>item"`,
    export item1: [string] `xml:"Items>item1"`,
}

export struct NestedOrder {
    export xml_name: struct {} `xml:"result"`,
    export field1: string `xml:"parent>c"`,
    export field2: string `xml:"parent>b"`,
    export field3: string `xml:"parent>a"`,
}

export struct MixedNested {
    export xml_name: struct {} `xml:"result"`,
    export a: string `xml:"parent1>a"`,
    export b: string `xml:"b"`,
    export c: string `xml:"parent1>parent2>c"`,
    export d: string `xml:"parent1>d"`,
}

export struct NilTest {
    export a: any `xml:"parent1>parent2>a"`,
    export b: any `xml:"parent1>b"`,
    export c: any `xml:"parent1>parent2>c"`,
}

export struct Service {
    export xml_name: struct {} `xml:"service"`,
    export domain: &Domain `xml:"host>domain"`,
    export port: &Port `xml:"host>port"`,
    export extra1: any `xml:"Extra1"`,
    export extra2: any `xml:"host>extra2"`,
}

let mutable nil_struct: &Ship

export struct EmbedA {
    export EmbedC,
    export embed_b: EmbedB `xml:"EmbedB"`,
    export field_a: string `xml:"FieldA"`,
    private EmbedD,
}

export struct EmbedB {
    export field_b: string `xml:"FieldB"`,
    export &EmbedC,
}

export struct EmbedC {
    export field_a1: string `xml:"FieldA>A1"`,
    export field_a2: string `xml:"FieldA>A2"`,
    export field_b: string `xml:"FieldB"`,
    export field_c: string `xml:"FieldC"`,
}

struct EmbedD {
    field_d: string `xml:"fieldD"`,
    export field_e: string `xml:"FieldE"`,
}

export struct NameCasing {
    export xml_name: struct {} `xml:"casing"`,
    export xy: string `xml:"Xy"`,
    export xy_2: string `xml:"XY"`,
    export xy_a: string `xml:"Xy,attr"`,
    export xya: string `xml:"XY,attr"`,
}

export struct NamePrecedence {
    export xml_name: Name `xml:"Parent"`,
    export from_tag: XMLNameWithoutTag `xml:"InTag"`,
    export from_name_val: XMLNameWithoutTag `xml:"FromNameVal"`,
    export from_name_tag: XMLNameWithTag,
    export in_field_name: string `xml:"InFieldName"`,
}

export struct XMLNameWithTag {
    export xml_name: Name `xml:"InXMLNameTag"`,
    export value: string `xml:",chardata"`,
}

export struct XMLNameWithoutTag {
    export xml_name: Name,
    export value: string `xml:",chardata"`,
}

export struct NameInField {
    export foo: Name `xml:"ns foo"`,
}

export struct AttrTest {
    export int: integer `xml:"Int,attr"`,
    export named: integer `xml:"int,attr"`,
    export float: float `xml:"Float,attr"`,
    export uint8: uint8 `xml:"Uint8,attr"`,
    export bool: boolean `xml:"Bool,attr"`,
    export str: string `xml:"Str,attr"`,
    export bytes: [byte] `xml:"Bytes,attr"`,
}

export struct AttrsTest {
    export attrs: [Attr] `xml:",any,attr"`,
    export int: integer `xml:"Int,attr"`,
    export named: integer `xml:"int,attr"`,
    export float: float `xml:"Float,attr"`,
    export uint8: uint8 `xml:"Uint8,attr"`,
    export bool: boolean `xml:"Bool,attr"`,
    export str: string `xml:"Str,attr"`,
    export bytes: [byte] `xml:"Bytes,attr"`,
}

export struct OmitAttrTest {
    export int: integer `xml:"Int,attr,omitempty"`,
    export named: integer `xml:"int,attr,omitempty"`,
    export float: float `xml:"Float,attr,omitempty"`,
    export uint8: uint8 `xml:"Uint8,attr,omitempty"`,
    export bool: boolean `xml:"Bool,attr,omitempty"`,
    export str: string `xml:"Str,attr,omitempty"`,
    export bytes: [byte] `xml:"Bytes,attr,omitempty"`,
    export p_str: &string `xml:"PStr,attr,omitempty"`,
}

export struct OmitFieldTest {
    export int: integer `xml:"Int,omitempty"`,
    export named: integer `xml:"int,omitempty"`,
    export float: float `xml:"Float,omitempty"`,
    export uint8: uint8 `xml:"Uint8,omitempty"`,
    export bool: boolean `xml:"Bool,omitempty"`,
    export str: string `xml:"Str,omitempty"`,
    export bytes: [byte] `xml:"Bytes,omitempty"`,
    export p_str: &string `xml:"PStr,omitempty"`,
    export ptr: &PresenceTest `xml:"Ptr,omitempty"`,
}

export struct AnyTest {
    export xml_name: struct {} `xml:"a"`,
    export nested: string `xml:"nested>value"`,
    export any_field: AnyHolder `xml:",any"`,
}

export struct AnyOmitTest {
    export xml_name: struct {} `xml:"a"`,
    export nested: string `xml:"nested>value"`,
    export any_field: &AnyHolder `xml:",any,omitempty"`,
}

export struct AnySliceTest {
    export xml_name: struct {} `xml:"a"`,
    export nested: string `xml:"nested>value"`,
    export any_field: [AnyHolder] `xml:",any"`,
}

export struct AnyHolder {
    export xml_name: Name,
    export xml: string `xml:",innerxml"`,
}

export struct RecurseA {
    export a: string `xml:"A"`,
    export b: &RecurseB `xml:"B"`,
}

export struct RecurseB {
    export a: &RecurseA `xml:"A"`,
    export b: string `xml:"B"`,
}

export struct PresenceTest {
    export exists: &struct {} `xml:"Exists"`,
}

export struct IgnoreTest {
    export public_secret: string `xml:"-"`,
}

export type MyBytes = [byte]

export struct Data {
    export bytes: [byte] `xml:"Bytes"`,
    export attr: [byte] `xml:"Attr,attr"`,
    export custom: MyBytes `xml:"Custom"`,
}

export struct Plain {
    export v: any `xml:"V"`,
}

export type MyInt = integer

export struct EmbedInt {
    export MyInt,
}

export struct Strings {
    export x: [string] `xml:"A>B,omitempty"`,
}

export struct PointerFieldsTest {
    export xml_name: Name `xml:"dummy"`,
    export name: &string `xml:"name,attr"`,
    export age: &uint `xml:"age,attr"`,
    export empty: &string `xml:"empty,attr"`,
    export contents: &string `xml:",chardata"`,
}

export struct ChardataEmptyTest {
    export xml_name: Name `xml:"test"`,
    export contents: &string `xml:",chardata"`,
}

export struct PointerAnonFields {
    export &MyInt,
    export &NamedType,
}

export struct MyMarshalerTest {}

export function (m: &MyMarshalerTest).marshal_xml(mutable e: &Encoder, start: StartElement) -> Error {
    e.encode_token(start)
    e.encode_token("hello world" as [byte] as CharData)
    e.encode_token(EndElement { name: start.name })
    return nil
}

export struct MyMarshalerAttrTest {}

export function (m: &MyMarshalerAttrTest).marshal_xml_attr(name: Name) -> (Attr, Error) {
    return (Attr { name: name, value: "hello world" }, nil)
}

export function (m: &MyMarshalerAttrTest).unmarshal_xml_attr(attr: Attr) -> Error {
    return nil
}

export struct MarshalerStruct {
    export foo: MyMarshalerAttrTest `xml:"Foo,attr"`,
}

export struct InnerStruct {
    export xml_name: Name `xml:"testns outer"`,
}

export struct OuterStruct {
    export InnerStruct,
    export int_attr: integer `xml:"int,attr"`,
}

export struct OuterNamedStruct {
    export InnerStruct,
    export xml_name: Name `xml:"outerns test"`,
    export int_attr: integer `xml:"int,attr"`,
}

export struct OuterNamedOrderedStruct {
    export xml_name: Name `xml:"outerns test"`,
    export InnerStruct,
    export int_attr: integer `xml:"int,attr"`,
}

export struct OuterOuterStruct {
    export OuterStruct,
}

export struct NestedAndChardata {
    export ab: [string] `xml:"A>B"`,
    export chardata: string `xml:",chardata"`,
}

export struct NestedAndComment {
    export ab: [string] `xml:"A>B"`,
    export comment: string `xml:",comment"`,
}

export struct CDataTest {
    export chardata: string `xml:",cdata"`,
}

export struct NestedAndCData {
    export ab: [string] `xml:"A>B"`,
    export cdata: string `xml:",cdata"`,
}

function ifaceptr(mutable x: any) -> any {
    return &x
}

function stringptr(mutable x: string) -> &string {
    return &x
}

export struct T1 {}

export struct T2 {}

export struct IndirComment {
    export t1: T1 `xml:"T1"`,
    export comment: &string `xml:",comment"`,
    export t2: T2 `xml:"T2"`,
}

export struct DirectComment {
    export t1: T1 `xml:"T1"`,
    export comment: string `xml:",comment"`,
    export t2: T2 `xml:"T2"`,
}

export struct IfaceComment {
    export t1: T1 `xml:"T1"`,
    export comment: any `xml:",comment"`,
    export t2: T2 `xml:"T2"`,
}

export struct IndirChardata {
    export t1: T1 `xml:"T1"`,
    export chardata: &string `xml:",chardata"`,
    export t2: T2 `xml:"T2"`,
}

export struct DirectChardata {
    export t1: T1 `xml:"T1"`,
    export chardata: string `xml:",chardata"`,
    export t2: T2 `xml:"T2"`,
}

export struct IfaceChardata {
    export t1: T1 `xml:"T1"`,
    export chardata: any `xml:",chardata"`,
    export t2: T2 `xml:"T2"`,
}

export struct IndirCDATA {
    export t1: T1 `xml:"T1"`,
    export cdata: &string `xml:",cdata"`,
    export t2: T2 `xml:"T2"`,
}

export struct DirectCDATA {
    export t1: T1 `xml:"T1"`,
    export cdata: string `xml:",cdata"`,
    export t2: T2 `xml:"T2"`,
}

export struct IfaceCDATA {
    export t1: T1 `xml:"T1"`,
    export cdata: any `xml:",cdata"`,
    export t2: T2 `xml:"T2"`,
}

export struct IndirInnerXML {
    export t1: T1 `xml:"T1"`,
    export inner_xml: &string `xml:",innerxml"`,
    export t2: T2 `xml:"T2"`,
}

export struct DirectInnerXML {
    export t1: T1 `xml:"T1"`,
    export inner_xml: string `xml:",innerxml"`,
    export t2: T2 `xml:"T2"`,
}

export struct IfaceInnerXML {
    export t1: T1 `xml:"T1"`,
    export inner_xml: any `xml:",innerxml"`,
    export t2: T2 `xml:"T2"`,
}

export struct IndirElement {
    export t1: T1 `xml:"T1"`,
    export element: &string `xml:"Element"`,
    export t2: T2 `xml:"T2"`,
}

export struct DirectElement {
    export t1: T1 `xml:"T1"`,
    export element: string `xml:"Element"`,
    export t2: T2 `xml:"T2"`,
}

export struct IfaceElement {
    export t1: T1 `xml:"T1"`,
    export element: any `xml:"Element"`,
    export t2: T2 `xml:"T2"`,
}

export struct IndirOmitEmpty {
    export t1: T1 `xml:"T1"`,
    export omit_empty: &string `xml:"OmitEmpty,omitempty"`,
    export t2: T2 `xml:"T2"`,
}

export struct DirectOmitEmpty {
    export t1: T1 `xml:"T1"`,
    export omit_empty: string `xml:"OmitEmpty,omitempty"`,
    export t2: T2 `xml:"T2"`,
}

export struct IfaceOmitEmpty {
    export t1: T1 `xml:"T1"`,
    export omit_empty: any `xml:"OmitEmpty,omitempty"`,
    export t2: T2 `xml:"T2"`,
}

export struct IndirAny {
    export t1: T1 `xml:"T1"`,
    export any: &string `xml:",any"`,
    export t2: T2 `xml:"T2"`,
}

export struct DirectAny {
    export t1: T1 `xml:"T1"`,
    export any: string `xml:",any"`,
    export t2: T2 `xml:"T2"`,
}

export struct IfaceAny {
    export t1: T1 `xml:"T1"`,
    export any: any `xml:",any"`,
    export t2: T2 `xml:"T2"`,
}

export struct Generic<T> {
    export x: T `xml:"X"`,
}

let mutable name_attr = "Sarah"

let mutable age_attr = 12 as uint

let mutable contents_attr = "lorem ipsum"

let mutable empty = ""

// Unless explicitly stated as such (or *Plain), all of the
// tests below are two-way tests. When introducing new tests,
// please try to make them two-way as well to ensure that
// marshaling and unmarshaling are as symmetrical as feasible.
let marshal_tests: [struct { export value: any, export expect_xml: string, export marshal_only: boolean, export marshal_error: string, export unmarshal_only: boolean, export unmarshal_error: string }] = [struct { export value: any, export expect_xml: string, export marshal_only: boolean, export marshal_error: string, export unmarshal_only: boolean, export unmarshal_error: string } { value: nil, expect_xml: "", marshal_only: true }, struct { export value: any, export expect_xml: string, export marshal_only: boolean, export marshal_error: string, export unmarshal_only: boolean, export unmarshal_error: string } { value: nil_struct, expect_xml: "", marshal_only: true }, struct { export value: any, export expect_xml: string, export marshal_only: boolean, export marshal_error: string, export unmarshal_only: boolean, export unmarshal_error: string } { value: &Plain { v: true }, expect_xml: "<Plain><V>true</V></Plain>" }, struct { export value: any, export expect_xml: string, export marshal_only: boolean, export marshal_error: string, export unmarshal_only: boolean, export unmarshal_error: string } { value: &Plain { v: false }, expect_xml: "<Plain><V>false</V></Plain>" }, struct { export value: any, export expect_xml: string, export marshal_only: boolean, export marshal_error: string, export unmarshal_only: boolean, export unmarshal_error: string } { value: &Plain { v: 42 as integer }, expect_xml: "<Plain><V>42</V></Plain>" }, struct { export value: any, export expect_xml: string, export marshal_only: boolean, export marshal_error: string, export unmarshal_only: boolean, export unmarshal_error: string } { value: &Plain { v: 42 as int8 }, expect_xml: "<Plain><V>42</V></Plain>" }, struct { export value: any, export expect_xml: string, export marshal_only: boolean, export marshal_error: string, export unmarshal_only: boolean, export unmarshal_error: string } { value: &Plain { v: 42 as int16 }, expect_xml: "<Plain><V>42</V></Plain>" }, struct { export value: any, export expect_xml: string, export marshal_only: boolean, export marshal_error: string, export unmarshal_only: boolean, export unmarshal_error: string } { value: &Plain { v: 42 as int32 }, expect_xml: "<Plain><V>42</V></Plain>" }, struct { export value: any, export expect_xml: string, export marshal_only: boolean, export marshal_error: string, export unmarshal_only: boolean, export unmarshal_error: string } { value: &Plain { v: 42 as uint }, expect_xml: "<Plain><V>42</V></Plain>" }, struct { export value: any, export expect_xml: string, export marshal_only: boolean, export marshal_error: string, export unmarshal_only: boolean, export unmarshal_error: string } { value: &Plain { v: 42 as uint8 }, expect_xml: "<Plain><V>42</V></Plain>" }, struct { export value: any, export expect_xml: string, export marshal_only: boolean, export marshal_error: string, export unmarshal_only: boolean, export unmarshal_error: string } { value: &Plain { v: 42 as uint16 }, expect_xml: "<Plain><V>42</V></Plain>" }, struct { export value: any, export expect_xml: string, export marshal_only: boolean, export marshal_error: string, export unmarshal_only: boolean, export unmarshal_error: string } { value: &Plain { v: 42 as uint32 }, expect_xml: "<Plain><V>42</V></Plain>" }, struct { export value: any, export expect_xml: string, export marshal_only: boolean, export marshal_error: string, export unmarshal_only: boolean, export unmarshal_error: string } { value: &Plain { v: 1.25 as float32 }, expect_xml: "<Plain><V>1.25</V></Plain>" }, struct { export value: any, export expect_xml: string, export marshal_only: boolean, export marshal_error: string, export unmarshal_only: boolean, export unmarshal_error: string } { value: &Plain { v: 1.25 as float }, expect_xml: "<Plain><V>1.25</V></Plain>" }, struct { export value: any, export expect_xml: string, export marshal_only: boolean, export marshal_error: string, export unmarshal_only: boolean, export unmarshal_error: string } { value: &Plain { v: 0xFFDD as uintptr }, expect_xml: "<Plain><V>65501</V></Plain>" }, struct { export value: any, export expect_xml: string, export marshal_only: boolean, export marshal_error: string, export unmarshal_only: boolean, export unmarshal_error: string } { value: &Plain { v: "gopher" }, expect_xml: "<Plain><V>gopher</V></Plain>" }, struct { export value: any, export expect_xml: string, export marshal_only: boolean, export marshal_error: string, export unmarshal_only: boolean, export unmarshal_error: string } { value: &Plain { v: "gopher" as [byte] }, expect_xml: "<Plain><V>gopher</V></Plain>" }, struct { export value: any, export expect_xml: string, export marshal_only: boolean, export marshal_error: string, export unmarshal_only: boolean, export unmarshal_error: string } { value: &Plain { v: "</>" }, expect_xml: "<Plain><V>&lt;/&gt;</V></Plain>" }, struct { export value: any, export expect_xml: string, export marshal_only: boolean, export marshal_error: string, export unmarshal_only: boolean, export unmarshal_error: string } { value: &Plain { v: "</>" as [byte] }, expect_xml: "<Plain><V>&lt;/&gt;</V></Plain>" }, struct { export value: any, export expect_xml: string, export marshal_only: boolean, export marshal_error: string, export unmarshal_only: boolean, export unmarshal_error: string } { value: &Plain { v: ([byte; 3]) { '<', '/', '>' } }, expect_xml: "<Plain><V>&lt;/&gt;</V></Plain>" }, struct { export value: any, export expect_xml: string, export marshal_only: boolean, export marshal_error: string, export unmarshal_only: boolean, export unmarshal_error: string } { value: &Plain { v: "potato" as NamedType }, expect_xml: "<Plain><V>potato</V></Plain>" }, struct { export value: any, export expect_xml: string, export marshal_only: boolean, export marshal_error: string, export unmarshal_only: boolean, export unmarshal_error: string } { value: &Plain { v: ([integer]) { 1, 2, 3 } }, expect_xml: "<Plain><V>1</V><V>2</V><V>3</V></Plain>" }, struct { export value: any, export expect_xml: string, export marshal_only: boolean, export marshal_error: string, export unmarshal_only: boolean, export unmarshal_error: string } { value: &Plain { v: ([integer; 3]) { 1, 2, 3 } }, expect_xml: "<Plain><V>1</V><V>2</V><V>3</V></Plain>" }, struct { export value: any, export expect_xml: string, export marshal_only: boolean, export marshal_error: string, export unmarshal_only: boolean, export unmarshal_error: string } { value: ifaceptr(true), marshal_only: true, expect_xml: "<bool>true</bool>" }, struct { export value: any, export expect_xml: string, export marshal_only: boolean, export marshal_error: string, export unmarshal_only: boolean, export unmarshal_error: string } { value: &Plain { v: time::unix(1e9, 123456789).utc() }, expect_xml: "<Plain><V>2001-09-09T01:46:40.123456789Z</V></Plain>" }, struct { export value: any, export expect_xml: string, export marshal_only: boolean, export marshal_error: string, export unmarshal_only: boolean, export unmarshal_error: string } { value: &PresenceTest { exists: &struct {} }, expect_xml: "<PresenceTest><Exists></Exists></PresenceTest>" }, struct { export value: any, export expect_xml: string, export marshal_only: boolean, export marshal_error: string, export unmarshal_only: boolean, export unmarshal_error: string } { value: &PresenceTest {}, expect_xml: "<PresenceTest></PresenceTest>" }, struct { export value: any, export expect_xml: string, export marshal_only: boolean, export marshal_error: string, export unmarshal_only: boolean, export unmarshal_error: string } { value: &Data {}, expect_xml: "<Data></Data>", unmarshal_only: true }, struct { export value: any, export expect_xml: string, export marshal_only: boolean, export marshal_error: string, export unmarshal_only: boolean, export unmarshal_error: string } { value: &Data { bytes: ([byte])::with_length(0), custom: MyBytes::with_length(0), attr: ([byte])::with_length(0) }, expect_xml: "<Data Attr=\"\"><Bytes></Bytes><Custom></Custom></Data>", unmarshal_only: true }, struct { export value: any, export expect_xml: string, export marshal_only: boolean, export marshal_error: string, export unmarshal_only: boolean, export unmarshal_error: string } { value: &Data { bytes: "ab" as [byte], custom: "cd" as MyBytes, attr: ['v'] }, expect_xml: "<Data Attr=\"v\"><Bytes>ab</Bytes><Custom>cd</Custom></Data>" }, struct { export value: any, export expect_xml: string, export marshal_only: boolean, export marshal_error: string, export unmarshal_only: boolean, export unmarshal_error: string } { value: &SecretAgent { handle: "007", identity: "James Bond", obfuscate: "<redacted/>" }, expect_xml: "<agent handle=\"007\"><Identity>James Bond</Identity><redacted/></agent>", marshal_only: true }, struct { export value: any, export expect_xml: string, export marshal_only: boolean, export marshal_error: string, export unmarshal_only: boolean, export unmarshal_error: string } { value: &SecretAgent { handle: "007", identity: "James Bond", obfuscate: "<Identity>James Bond</Identity><redacted/>" }, expect_xml: "<agent handle=\"007\"><Identity>James Bond</Identity><redacted/></agent>", unmarshal_only: true }, struct { export value: any, export expect_xml: string, export marshal_only: boolean, export marshal_error: string, export unmarshal_only: boolean, export unmarshal_error: string } { value: &Port { type: "ssl", number: "443" }, expect_xml: "<port type=\"ssl\">443</port>" }, struct { export value: any, export expect_xml: string, export marshal_only: boolean, export marshal_error: string, export unmarshal_only: boolean, export unmarshal_error: string } { value: &Port { number: "443" }, expect_xml: "<port>443</port>" }, struct { export value: any, export expect_xml: string, export marshal_only: boolean, export marshal_error: string, export unmarshal_only: boolean, export unmarshal_error: string } { value: &Port { type: "<unix>" }, expect_xml: "<port type=\"&lt;unix&gt;\"></port>" }, struct { export value: any, export expect_xml: string, export marshal_only: boolean, export marshal_error: string, export unmarshal_only: boolean, export unmarshal_error: string } { value: &Port { number: "443", comment: "https" }, expect_xml: "<port><!--https-->443</port>" }, struct { export value: any, export expect_xml: string, export marshal_only: boolean, export marshal_error: string, export unmarshal_only: boolean, export unmarshal_error: string } { value: &Port { number: "443", comment: "add space-" }, expect_xml: "<port><!--add space- -->443</port>", marshal_only: true }, struct { export value: any, export expect_xml: string, export marshal_only: boolean, export marshal_error: string, export unmarshal_only: boolean, export unmarshal_error: string } { value: &Domain { name: "google.com&friends" as [byte] }, expect_xml: "<domain>google.com&amp;friends</domain>" }, struct { export value: any, export expect_xml: string, export marshal_only: boolean, export marshal_error: string, export unmarshal_only: boolean, export unmarshal_error: string } { value: &Domain { name: "google.com" as [byte], comment: " &friends " as [byte] }, expect_xml: "<domain>google.com<!-- &friends --></domain>" }, struct { export value: any, export expect_xml: string, export marshal_only: boolean, export marshal_error: string, export unmarshal_only: boolean, export unmarshal_error: string } { value: &Book { title: "Pride & Prejudice" }, expect_xml: "<book>Pride &amp; Prejudice</book>" }, struct { export value: any, export expect_xml: string, export marshal_only: boolean, export marshal_error: string, export unmarshal_only: boolean, export unmarshal_error: string } { value: &Event { year: -3114 }, expect_xml: "<event>-3114</event>" }, struct { export value: any, export expect_xml: string, export marshal_only: boolean, export marshal_error: string, export unmarshal_only: boolean, export unmarshal_error: string } { value: &Movie { length: 13440 }, expect_xml: "<movie>13440</movie>" }, struct { export value: any, export expect_xml: string, export marshal_only: boolean, export marshal_error: string, export unmarshal_only: boolean, export unmarshal_error: string } { value: &Pi { approximation: 3.14159265 }, expect_xml: "<pi>3.1415927</pi>" }, struct { export value: any, export expect_xml: string, export marshal_only: boolean, export marshal_error: string, export unmarshal_only: boolean, export unmarshal_error: string } { value: &Universe { visible: 9.3e13 }, expect_xml: "<universe>9.3e+13</universe>" }, struct { export value: any, export expect_xml: string, export marshal_only: boolean, export marshal_error: string, export unmarshal_only: boolean, export unmarshal_error: string } { value: &Particle { has_mass: true }, expect_xml: "<particle>true</particle>" }, struct { export value: any, export expect_xml: string, export marshal_only: boolean, export marshal_error: string, export unmarshal_only: boolean, export unmarshal_error: string } { value: &Departure { when: parse_time("2013-01-09T00:15:00-09:00") }, expect_xml: "<departure>2013-01-09T00:15:00-09:00</departure>" }, struct { export value: any, export expect_xml: string, export marshal_only: boolean, export marshal_error: string, export unmarshal_only: boolean, export unmarshal_error: string } { value: atom_value, expect_xml: atom_xml }, struct { export value: any, export expect_xml: string, export marshal_only: boolean, export marshal_error: string, export unmarshal_only: boolean, export unmarshal_error: string } { value: &Generic<integer> { x: 1 }, expect_xml: "<Generic><X>1</X></Generic>" }, struct { export value: any, export expect_xml: string, export marshal_only: boolean, export marshal_error: string, export unmarshal_only: boolean, export unmarshal_error: string } { value: &Ship {
    name: "Heart of Gold",
    pilot: "Computer",
    age: 1,
    drive: IMPROBABILITY_DRIVE,
    passenger: [&Passenger { name: ["Zaphod", "Beeblebrox"], weight: 7.25 }, &Passenger { name: ["Trisha", "McMillen"], weight: 5.5 }, &Passenger { name: ["Ford", "Prefect"], weight: 7 }, &Passenger { name: ["Arthur", "Dent"], weight: 6.75 }],
}, expect_xml: "<spaceship name=\"Heart of Gold\" pilot=\"Computer\">" + "<drive>" + strconv::itoa(IMPROBABILITY_DRIVE as integer) + "</drive>" + "<age>1</age>" + "<passenger>" + "<name>Zaphod</name>" + "<name>Beeblebrox</name>" + "<weight>7.25</weight>" + "</passenger>" + "<passenger>" + "<name>Trisha</name>" + "<name>McMillen</name>" + "<weight>5.5</weight>" + "</passenger>" + "<passenger>" + "<name>Ford</name>" + "<name>Prefect</name>" + "<weight>7</weight>" + "</passenger>" + "<passenger>" + "<name>Arthur</name>" + "<name>Dent</name>" + "<weight>6.75</weight>" + "</passenger>" + "</spaceship>" }, struct { export value: any, export expect_xml: string, export marshal_only: boolean, export marshal_error: string, export unmarshal_only: boolean, export unmarshal_error: string } { value: &NestedItems { items: nil, item1: nil }, expect_xml: "<result>" + "<Items>" + "</Items>" + "</result>" }, struct { export value: any, export expect_xml: string, export marshal_only: boolean, export marshal_error: string, export unmarshal_only: boolean, export unmarshal_error: string } { value: &NestedItems { items: ([string])::with_length(0), item1: ([string])::with_length(0) }, expect_xml: "<result>" + "<Items>" + "</Items>" + "</result>", marshal_only: true }, struct { export value: any, export expect_xml: string, export marshal_only: boolean, export marshal_error: string, export unmarshal_only: boolean, export unmarshal_error: string } { value: &NestedItems { items: nil, item1: ["A"] }, expect_xml: "<result>" + "<Items>" + "<item1>A</item1>" + "</Items>" + "</result>" }, struct { export value: any, export expect_xml: string, export marshal_only: boolean, export marshal_error: string, export unmarshal_only: boolean, export unmarshal_error: string } { value: &NestedItems { items: ["A", "B"], item1: nil }, expect_xml: "<result>" + "<Items>" + "<item>A</item>" + "<item>B</item>" + "</Items>" + "</result>" }, struct { export value: any, export expect_xml: string, export marshal_only: boolean, export marshal_error: string, export unmarshal_only: boolean, export unmarshal_error: string } { value: &NestedItems { items: ["A", "B"], item1: ["C"] }, expect_xml: "<result>" + "<Items>" + "<item>A</item>" + "<item>B</item>" + "<item1>C</item1>" + "</Items>" + "</result>" }, struct { export value: any, export expect_xml: string, export marshal_only: boolean, export marshal_error: string, export unmarshal_only: boolean, export unmarshal_error: string } { value: &NestedOrder { field1: "C", field2: "B", field3: "A" }, expect_xml: "<result>" + "<parent>" + "<c>C</c>" + "<b>B</b>" + "<a>A</a>" + "</parent>" + "</result>" }, struct { export value: any, export expect_xml: string, export marshal_only: boolean, export marshal_error: string, export unmarshal_only: boolean, export unmarshal_error: string } { value: &NilTest { a: "A", b: nil, c: "C" }, expect_xml: "<NilTest>" + "<parent1>" + "<parent2><a>A</a></parent2>" + "<parent2><c>C</c></parent2>" + "</parent1>" + "</NilTest>", marshal_only: true }, struct { export value: any, export expect_xml: string, export marshal_only: boolean, export marshal_error: string, export unmarshal_only: boolean, export unmarshal_error: string } { value: &MixedNested { a: "A", b: "B", c: "C", d: "D" }, expect_xml: "<result>" + "<parent1><a>A</a></parent1>" + "<b>B</b>" + "<parent1>" + "<parent2><c>C</c></parent2>" + "<d>D</d>" + "</parent1>" + "</result>" }, struct { export value: any, export expect_xml: string, export marshal_only: boolean, export marshal_error: string, export unmarshal_only: boolean, export unmarshal_error: string } { value: &Service { port: &Port { number: "80" } }, expect_xml: "<service><host><port>80</port></host></service>" }, struct { export value: any, export expect_xml: string, export marshal_only: boolean, export marshal_error: string, export unmarshal_only: boolean, export unmarshal_error: string } { value: &Service {}, expect_xml: "<service></service>" }, struct { export value: any, export expect_xml: string, export marshal_only: boolean, export marshal_error: string, export unmarshal_only: boolean, export unmarshal_error: string } { value: &Service { port: &Port { number: "80" }, extra1: "A", extra2: "B" }, expect_xml: "<service>" + "<host><port>80</port></host>" + "<Extra1>A</Extra1>" + "<host><extra2>B</extra2></host>" + "</service>", marshal_only: true }, struct { export value: any, export expect_xml: string, export marshal_only: boolean, export marshal_error: string, export unmarshal_only: boolean, export unmarshal_error: string } { value: &Service { port: &Port { number: "80" }, extra2: "example" }, expect_xml: "<service>" + "<host><port>80</port></host>" + "<host><extra2>example</extra2></host>" + "</service>", marshal_only: true }, struct { export value: any, export expect_xml: string, export marshal_only: boolean, export marshal_error: string, export unmarshal_only: boolean, export unmarshal_error: string } { value: &struct { export xml_name: struct {} `xml:"space top"`, export a: string `xml:"x>a"`, export b: string `xml:"x>b"`, export c: string `xml:"space x>c"`, export c1: string `xml:"space1 x>c"`, export d1: string `xml:"space1 x>d"` } {
    a: "a",
    b: "b",
    c: "c",
    c1: "c1",
    d1: "d1",
}, expect_xml: "<top xmlns=\"space\">" + "<x><a>a</a><b>b</b><c xmlns=\"space\">c</c>" + "<c xmlns=\"space1\">c1</c>" + "<d xmlns=\"space1\">d1</d>" + "</x>" + "</top>" }, struct { export value: any, export expect_xml: string, export marshal_only: boolean, export marshal_error: string, export unmarshal_only: boolean, export unmarshal_error: string } { value: &struct { export xml_name: Name, export a: string `xml:"x>a"`, export b: string `xml:"x>b"`, export c: string `xml:"space x>c"`, export c1: string `xml:"space1 x>c"`, export d1: string `xml:"space1 x>d"` } {
    xml_name: Name { space: "space0", local: "top" },
    a: "a",
    b: "b",
    c: "c",
    c1: "c1",
    d1: "d1",
}, expect_xml: "<top xmlns=\"space0\">" + "<x><a>a</a><b>b</b>" + "<c xmlns=\"space\">c</c>" + "<c xmlns=\"space1\">c1</c>" + "<d xmlns=\"space1\">d1</d>" + "</x>" + "</top>" }, struct { export value: any, export expect_xml: string, export marshal_only: boolean, export marshal_error: string, export unmarshal_only: boolean, export unmarshal_error: string } { value: &struct { export xml_name: struct {} `xml:"top"`, export b: string `xml:"space x>b"`, export b1: string `xml:"space1 x>b"` } { b: "b", b1: "b1" }, expect_xml: "<top>" + "<x><b xmlns=\"space\">b</b>" + "<b xmlns=\"space1\">b1</b></x>" + "</top>" }, struct { export value: any, export expect_xml: string, export marshal_only: boolean, export marshal_error: string, export unmarshal_only: boolean, export unmarshal_error: string } { value: &EmbedA {
    EmbedC: EmbedC { field_a1: "", field_a2: "", field_b: "A.C.B", field_c: "A.C.C" },
    embed_b: EmbedB { field_b: "A.B.B", EmbedC: &EmbedC { field_a1: "A.B.C.A1", field_a2: "A.B.C.A2", field_b: "", field_c: "A.B.C.C" } },
    field_a: "A.A",
    EmbedD: EmbedD { field_e: "A.D.E" },
}, expect_xml: "<EmbedA>" + "<FieldB>A.C.B</FieldB>" + "<FieldC>A.C.C</FieldC>" + "<EmbedB>" + "<FieldB>A.B.B</FieldB>" + "<FieldA>" + "<A1>A.B.C.A1</A1>" + "<A2>A.B.C.A2</A2>" + "</FieldA>" + "<FieldC>A.B.C.C</FieldC>" + "</EmbedB>" + "<FieldA>A.A</FieldA>" + "<FieldE>A.D.E</FieldE>" + "</EmbedA>" }, struct { export value: any, export expect_xml: string, export marshal_only: boolean, export marshal_error: string, export unmarshal_only: boolean, export unmarshal_error: string } { value: &EmbedB {}, expect_xml: "<EmbedB><FieldB></FieldB></EmbedB>" }, struct { export value: any, export expect_xml: string, export marshal_only: boolean, export marshal_error: string, export unmarshal_only: boolean, export unmarshal_error: string } { value: &PointerAnonFields {}, expect_xml: "<PointerAnonFields></PointerAnonFields>" }, struct { export value: any, export expect_xml: string, export marshal_only: boolean, export marshal_error: string, export unmarshal_only: boolean, export unmarshal_error: string } { value: &NameCasing { xy: "mixed", xy_2: "upper", xy_a: "mixedA", xya: "upperA" }, expect_xml: "<casing Xy=\"mixedA\" XY=\"upperA\"><Xy>mixed</Xy><XY>upper</XY></casing>" }, struct { export value: any, export expect_xml: string, export marshal_only: boolean, export marshal_error: string, export unmarshal_only: boolean, export unmarshal_error: string } { value: &NamePrecedence {
    from_tag: XMLNameWithoutTag { value: "A" },
    from_name_val: XMLNameWithoutTag { xml_name: Name { local: "InXMLName" }, value: "B" },
    from_name_tag: XMLNameWithTag { value: "C" },
    in_field_name: "D",
}, expect_xml: "<Parent>" + "<InTag>A</InTag>" + "<InXMLName>B</InXMLName>" + "<InXMLNameTag>C</InXMLNameTag>" + "<InFieldName>D</InFieldName>" + "</Parent>", marshal_only: true }, struct { export value: any, export expect_xml: string, export marshal_only: boolean, export marshal_error: string, export unmarshal_only: boolean, export unmarshal_error: string } { value: &NamePrecedence {
    xml_name: Name { local: "Parent" },
    from_tag: XMLNameWithoutTag { xml_name: Name { local: "InTag" }, value: "A" },
    from_name_val: XMLNameWithoutTag { xml_name: Name { local: "FromNameVal" }, value: "B" },
    from_name_tag: XMLNameWithTag { xml_name: Name { local: "InXMLNameTag" }, value: "C" },
    in_field_name: "D",
}, expect_xml: "<Parent>" + "<InTag>A</InTag>" + "<FromNameVal>B</FromNameVal>" + "<InXMLNameTag>C</InXMLNameTag>" + "<InFieldName>D</InFieldName>" + "</Parent>", unmarshal_only: true }, struct { export value: any, export expect_xml: string, export marshal_only: boolean, export marshal_error: string, export unmarshal_only: boolean, export unmarshal_error: string } { value: &NameInField { foo: Name { space: "ns", local: "foo" } }, expect_xml: "<NameInField><foo xmlns=\"ns\"></foo></NameInField>" }, struct { export value: any, export expect_xml: string, export marshal_only: boolean, export marshal_error: string, export unmarshal_only: boolean, export unmarshal_error: string } { value: &NameInField { foo: Name { space: "ns", local: "foo" } }, expect_xml: "<NameInField><foo xmlns=\"ns\"><ignore></ignore></foo></NameInField>", unmarshal_only: true }, struct { export value: any, export expect_xml: string, export marshal_only: boolean, export marshal_error: string, export unmarshal_only: boolean, export unmarshal_error: string } { value: &NameInField {}, expect_xml: "<NameInField><foo xmlns=\"ns\"></foo></NameInField>", marshal_only: true }, struct { export value: any, export expect_xml: string, export marshal_only: boolean, export marshal_error: string, export unmarshal_only: boolean, export unmarshal_error: string } { value: &AttrTest { int: 8, named: 9, float: 23.5, uint8: 255, bool: true, str: "str", bytes: "byt" as [byte] }, expect_xml: "<AttrTest Int=\"8\" int=\"9\" Float=\"23.5\" Uint8=\"255\"" + " Bool=\"true\" Str=\"str\" Bytes=\"byt\"></AttrTest>" }, struct { export value: any, export expect_xml: string, export marshal_only: boolean, export marshal_error: string, export unmarshal_only: boolean, export unmarshal_error: string } { value: &AttrTest { bytes: ([byte])::with_length(0) }, expect_xml: "<AttrTest Int=\"0\" int=\"0\" Float=\"0\" Uint8=\"0\"" + " Bool=\"false\" Str=\"\" Bytes=\"\"></AttrTest>" }, struct { export value: any, export expect_xml: string, export marshal_only: boolean, export marshal_error: string, export unmarshal_only: boolean, export unmarshal_error: string } { value: &AttrsTest { attrs: [
    Attr { name: Name { local: "Answer" }, value: "42" },
    Attr { name: Name { local: "Int" }, value: "8" },
    Attr { name: Name { local: "int" }, value: "9" },
    Attr { name: Name { local: "Float" }, value: "23.5" },
    Attr { name: Name { local: "Uint8" }, value: "255" },
    Attr { name: Name { local: "Bool" }, value: "true" },
    Attr { name: Name { local: "Str" }, value: "str" },
    Attr { name: Name { local: "Bytes" }, value: "byt" }
] }, expect_xml: "<AttrsTest Answer=\"42\" Int=\"8\" int=\"9\" Float=\"23.5\" Uint8=\"255\" Bool=\"true\" Str=\"str\" Bytes=\"byt\" Int=\"0\" int=\"0\" Float=\"0\" Uint8=\"0\" Bool=\"false\" Str=\"\" Bytes=\"\"></AttrsTest>", marshal_only: true }, struct { export value: any, export expect_xml: string, export marshal_only: boolean, export marshal_error: string, export unmarshal_only: boolean, export unmarshal_error: string } { value: &AttrsTest {
    attrs: [Attr { name: Name { local: "Answer" }, value: "42" }],
    int: 8,
    named: 9,
    float: 23.5,
    uint8: 255,
    bool: true,
    str: "str",
    bytes: "byt" as [byte],
}, expect_xml: "<AttrsTest Answer=\"42\" Int=\"8\" int=\"9\" Float=\"23.5\" Uint8=\"255\" Bool=\"true\" Str=\"str\" Bytes=\"byt\"></AttrsTest>" }, struct { export value: any, export expect_xml: string, export marshal_only: boolean, export marshal_error: string, export unmarshal_only: boolean, export unmarshal_error: string } { value: &AttrsTest { attrs: [
    Attr { name: Name { local: "Int" }, value: "0" },
    Attr { name: Name { local: "int" }, value: "0" },
    Attr { name: Name { local: "Float" }, value: "0" },
    Attr { name: Name { local: "Uint8" }, value: "0" },
    Attr { name: Name { local: "Bool" }, value: "false" },
    Attr { name: Name { local: "Str" } }, Attr { name: Name { local: "Bytes" } }
], bytes: ([byte])::with_length(0) }, expect_xml: "<AttrsTest Int=\"0\" int=\"0\" Float=\"0\" Uint8=\"0\" Bool=\"false\" Str=\"\" Bytes=\"\" Int=\"0\" int=\"0\" Float=\"0\" Uint8=\"0\" Bool=\"false\" Str=\"\" Bytes=\"\"></AttrsTest>", marshal_only: true }, struct { export value: any, export expect_xml: string, export marshal_only: boolean, export marshal_error: string, export unmarshal_only: boolean, export unmarshal_error: string } { value: &OmitAttrTest {
    int: 8,
    named: 9,
    float: 23.5,
    uint8: 255,
    bool: true,
    str: "str",
    bytes: "byt" as [byte],
    p_str: &empty,
}, expect_xml: "<OmitAttrTest Int=\"8\" int=\"9\" Float=\"23.5\" Uint8=\"255\"" + " Bool=\"true\" Str=\"str\" Bytes=\"byt\" PStr=\"\"></OmitAttrTest>" }, struct { export value: any, export expect_xml: string, export marshal_only: boolean, export marshal_error: string, export unmarshal_only: boolean, export unmarshal_error: string } { value: &OmitAttrTest {}, expect_xml: "<OmitAttrTest></OmitAttrTest>" }, struct { export value: any, export expect_xml: string, export marshal_only: boolean, export marshal_error: string, export unmarshal_only: boolean, export unmarshal_error: string } { value: &PointerFieldsTest { name: &name_attr, age: &age_attr, contents: &contents_attr }, expect_xml: "<dummy name=\"Sarah\" age=\"12\">lorem ipsum</dummy>", marshal_only: true }, struct { export value: any, export expect_xml: string, export marshal_only: boolean, export marshal_error: string, export unmarshal_only: boolean, export unmarshal_error: string } { value: &ChardataEmptyTest {}, expect_xml: "<test></test>", marshal_only: true }, struct { export value: any, export expect_xml: string, export marshal_only: boolean, export marshal_error: string, export unmarshal_only: boolean, export unmarshal_error: string } { value: &OmitFieldTest {
    int: 8,
    named: 9,
    float: 23.5,
    uint8: 255,
    bool: true,
    str: "str",
    bytes: "byt" as [byte],
    p_str: &empty,
    ptr: &PresenceTest {},
}, expect_xml: "<OmitFieldTest>" + "<Int>8</Int>" + "<int>9</int>" + "<Float>23.5</Float>" + "<Uint8>255</Uint8>" + "<Bool>true</Bool>" + "<Str>str</Str>" + "<Bytes>byt</Bytes>" + "<PStr></PStr>" + "<Ptr></Ptr>" + "</OmitFieldTest>" }, struct { export value: any, export expect_xml: string, export marshal_only: boolean, export marshal_error: string, export unmarshal_only: boolean, export unmarshal_error: string } { value: &OmitFieldTest {}, expect_xml: "<OmitFieldTest></OmitFieldTest>" }, struct { export value: any, export expect_xml: string, export marshal_only: boolean, export marshal_error: string, export unmarshal_only: boolean, export unmarshal_error: string } { expect_xml: "<a><nested><value>known</value></nested><other><sub>unknown</sub></other></a>", value: &AnyTest { nested: "known", any_field: AnyHolder { xml_name: Name { local: "other" }, xml: "<sub>unknown</sub>" } } }, struct { export value: any, export expect_xml: string, export marshal_only: boolean, export marshal_error: string, export unmarshal_only: boolean, export unmarshal_error: string } { value: &AnyTest { nested: "known", any_field: AnyHolder { xml: "<unknown/>", xml_name: Name { local: "AnyField" } } }, expect_xml: "<a><nested><value>known</value></nested><AnyField><unknown/></AnyField></a>" }, struct { export value: any, export expect_xml: string, export marshal_only: boolean, export marshal_error: string, export unmarshal_only: boolean, export unmarshal_error: string } { expect_xml: "<a><nested><value>b</value></nested></a>", value: &AnyOmitTest { nested: "b" } }, struct { export value: any, export expect_xml: string, export marshal_only: boolean, export marshal_error: string, export unmarshal_only: boolean, export unmarshal_error: string } { expect_xml: "<a><nested><value>b</value></nested><c><d>e</d></c><g xmlns=\"f\"><h>i</h></g></a>", value: &AnySliceTest { nested: "b", any_field: [AnyHolder { xml_name: Name { local: "c" }, xml: "<d>e</d>" }, AnyHolder { xml_name: Name { space: "f", local: "g" }, xml: "<h>i</h>" }] } }, struct { export value: any, export expect_xml: string, export marshal_only: boolean, export marshal_error: string, export unmarshal_only: boolean, export unmarshal_error: string } { expect_xml: "<a><nested><value>b</value></nested></a>", value: &AnySliceTest { nested: "b" } }, struct { export value: any, export expect_xml: string, export marshal_only: boolean, export marshal_error: string, export unmarshal_only: boolean, export unmarshal_error: string } { value: &RecurseA { a: "a1", b: &RecurseB { a: &RecurseA { a: "a2", b: nil }, b: "b1" } }, expect_xml: "<RecurseA><A>a1</A><B><A><A>a2</A></A><B>b1</B></B></RecurseA>" }, struct { export value: any, export expect_xml: string, export marshal_only: boolean, export marshal_error: string, export unmarshal_only: boolean, export unmarshal_error: string } { expect_xml: "<IgnoreTest></IgnoreTest>", value: &IgnoreTest {} }, struct { export value: any, export expect_xml: string, export marshal_only: boolean, export marshal_error: string, export unmarshal_only: boolean, export unmarshal_error: string } { expect_xml: "<IgnoreTest></IgnoreTest>", value: &IgnoreTest { public_secret: "can't tell" }, marshal_only: true }, struct { export value: any, export expect_xml: string, export marshal_only: boolean, export marshal_error: string, export unmarshal_only: boolean, export unmarshal_error: string } { expect_xml: "<IgnoreTest><PublicSecret>ignore me</PublicSecret></IgnoreTest>", value: &IgnoreTest {}, unmarshal_only: true }, struct { export value: any, export expect_xml: string, export marshal_only: boolean, export marshal_error: string, export unmarshal_only: boolean, export unmarshal_error: string } { expect_xml: "<a><nested><value>dquote: &#34;; squote: &#39;; ampersand: &amp;; less: &lt;; greater: &gt;;</value></nested><empty></empty></a>", value: &AnyTest { nested: "dquote: \"; squote: '; ampersand: &; less: <; greater: >;", any_field: AnyHolder { xml_name: Name { local: "empty" } } } }, struct { export value: any, export expect_xml: string, export marshal_only: boolean, export marshal_error: string, export unmarshal_only: boolean, export unmarshal_error: string } { expect_xml: "<a><nested><value>newline: &#xA;; cr: &#xD;; tab: &#x9;;</value></nested><AnyField></AnyField></a>", value: &AnyTest { nested: "newline: \n; cr: \r; tab: \t;", any_field: AnyHolder { xml_name: Name { local: "AnyField" } } } }, struct { export value: any, export expect_xml: string, export marshal_only: boolean, export marshal_error: string, export unmarshal_only: boolean, export unmarshal_error: string } { expect_xml: "<a><nested><value>1\r2\r\n3\n\r4\n5</value></nested></a>", value: &AnyTest { nested: "1\n2\n3\n\n4\n5" }, unmarshal_only: true }, struct { export value: any, export expect_xml: string, export marshal_only: boolean, export marshal_error: string, export unmarshal_only: boolean, export unmarshal_error: string } { expect_xml: "<EmbedInt><MyInt>42</MyInt></EmbedInt>", value: &EmbedInt { MyInt: 42 } }, struct { export value: any, export expect_xml: string, export marshal_only: boolean, export marshal_error: string, export unmarshal_only: boolean, export unmarshal_error: string } { expect_xml: "<CDataTest></CDataTest>", value: &CDataTest {} }, struct { export value: any, export expect_xml: string, export marshal_only: boolean, export marshal_error: string, export unmarshal_only: boolean, export unmarshal_error: string } { expect_xml: "<CDataTest><![CDATA[http://example.com/tests/1?foo=1&bar=baz]]></CDataTest>", value: &CDataTest { chardata: "http://example.com/tests/1?foo=1&bar=baz" } }, struct { export value: any, export expect_xml: string, export marshal_only: boolean, export marshal_error: string, export unmarshal_only: boolean, export unmarshal_error: string } { expect_xml: "<CDataTest><![CDATA[Literal <![CDATA[Nested]]]]><![CDATA[>!]]></CDataTest>", value: &CDataTest { chardata: "Literal <![CDATA[Nested]]>!" } }, struct { export value: any, export expect_xml: string, export marshal_only: boolean, export marshal_error: string, export unmarshal_only: boolean, export unmarshal_error: string } { expect_xml: "<CDataTest><![CDATA[<![CDATA[Nested]]]]><![CDATA[> Literal!]]></CDataTest>", value: &CDataTest { chardata: "<![CDATA[Nested]]> Literal!" } }, struct { export value: any, export expect_xml: string, export marshal_only: boolean, export marshal_error: string, export unmarshal_only: boolean, export unmarshal_error: string } { expect_xml: "<CDataTest><![CDATA[<![CDATA[Nested]]]]><![CDATA[> Literal! <![CDATA[Nested]]]]><![CDATA[> Literal!]]></CDataTest>", value: &CDataTest { chardata: "<![CDATA[Nested]]> Literal! <![CDATA[Nested]]> Literal!" } }, struct { export value: any, export expect_xml: string, export marshal_only: boolean, export marshal_error: string, export unmarshal_only: boolean, export unmarshal_error: string } { expect_xml: "<CDataTest><![CDATA[<![CDATA[<![CDATA[Nested]]]]><![CDATA[>]]]]><![CDATA[>]]></CDataTest>", value: &CDataTest { chardata: "<![CDATA[<![CDATA[Nested]]>]]>" } }, struct { export value: any, export expect_xml: string, export marshal_only: boolean, export marshal_error: string, export unmarshal_only: boolean, export unmarshal_error: string } { expect_xml: "<Strings><A></A></Strings>", value: &Strings {} }, struct { export value: any, export expect_xml: string, export marshal_only: boolean, export marshal_error: string, export unmarshal_only: boolean, export unmarshal_error: string } { expect_xml: "<MyMarshalerTest>hello world</MyMarshalerTest>", value: &MyMarshalerTest {} }, struct { export value: any, export expect_xml: string, export marshal_only: boolean, export marshal_error: string, export unmarshal_only: boolean, export unmarshal_error: string } { expect_xml: "<MarshalerStruct Foo=\"hello world\"></MarshalerStruct>", value: &MarshalerStruct {} }, struct { export value: any, export expect_xml: string, export marshal_only: boolean, export marshal_error: string, export unmarshal_only: boolean, export unmarshal_error: string } { expect_xml: "<outer xmlns=\"testns\" int=\"10\"></outer>", value: &OuterStruct { int_attr: 10 } }, struct { export value: any, export expect_xml: string, export marshal_only: boolean, export marshal_error: string, export unmarshal_only: boolean, export unmarshal_error: string } { expect_xml: "<test xmlns=\"outerns\" int=\"10\"></test>", value: &OuterNamedStruct { xml_name: Name { space: "outerns", local: "test" }, int_attr: 10 } }, struct { export value: any, export expect_xml: string, export marshal_only: boolean, export marshal_error: string, export unmarshal_only: boolean, export unmarshal_error: string } { expect_xml: "<test xmlns=\"outerns\" int=\"10\"></test>", value: &OuterNamedOrderedStruct { xml_name: Name { space: "outerns", local: "test" }, int_attr: 10 } }, struct { export value: any, export expect_xml: string, export marshal_only: boolean, export marshal_error: string, export unmarshal_only: boolean, export unmarshal_error: string } { expect_xml: "<outer xmlns=\"testns\" int=\"10\"></outer>", value: &OuterOuterStruct { OuterStruct: OuterStruct { int_attr: 10 } } }, struct { export value: any, export expect_xml: string, export marshal_only: boolean, export marshal_error: string, export unmarshal_only: boolean, export unmarshal_error: string } { expect_xml: "<NestedAndChardata><A><B></B><B></B></A>test</NestedAndChardata>", value: &NestedAndChardata { ab: ([string])::with_length(2), chardata: "test" } }, struct { export value: any, export expect_xml: string, export marshal_only: boolean, export marshal_error: string, export unmarshal_only: boolean, export unmarshal_error: string } { expect_xml: "<NestedAndComment><A><B></B><B></B></A><!--test--></NestedAndComment>", value: &NestedAndComment { ab: ([string])::with_length(2), comment: "test" } }, struct { export value: any, export expect_xml: string, export marshal_only: boolean, export marshal_error: string, export unmarshal_only: boolean, export unmarshal_error: string } { expect_xml: "<NestedAndCData><A><B></B><B></B></A><![CDATA[test]]></NestedAndCData>", value: &NestedAndCData { ab: ([string])::with_length(2), cdata: "test" } }, struct { export value: any, export expect_xml: string, export marshal_only: boolean, export marshal_error: string, export unmarshal_only: boolean, export unmarshal_error: string } { expect_xml: "<IndirComment><T1></T1><!--hi--><T2></T2></IndirComment>", value: &IndirComment { comment: stringptr("hi") }, marshal_only: true }, struct { export value: any, export expect_xml: string, export marshal_only: boolean, export marshal_error: string, export unmarshal_only: boolean, export unmarshal_error: string } { expect_xml: "<IndirComment><T1></T1><T2></T2></IndirComment>", value: &IndirComment { comment: stringptr("") }, marshal_only: true }, struct { export value: any, export expect_xml: string, export marshal_only: boolean, export marshal_error: string, export unmarshal_only: boolean, export unmarshal_error: string } { expect_xml: "<IndirComment><T1></T1><T2></T2></IndirComment>", value: &IndirComment { comment: nil }, marshal_error: "xml: bad type for comment field of xml.IndirComment" }, struct { export value: any, export expect_xml: string, export marshal_only: boolean, export marshal_error: string, export unmarshal_only: boolean, export unmarshal_error: string } { expect_xml: "<IndirComment><T1></T1><!--hi--><T2></T2></IndirComment>", value: &IndirComment { comment: nil }, unmarshal_only: true }, struct { export value: any, export expect_xml: string, export marshal_only: boolean, export marshal_error: string, export unmarshal_only: boolean, export unmarshal_error: string } { expect_xml: "<IfaceComment><T1></T1><!--hi--><T2></T2></IfaceComment>", value: &IfaceComment { comment: "hi" }, marshal_only: true }, struct { export value: any, export expect_xml: string, export marshal_only: boolean, export marshal_error: string, export unmarshal_only: boolean, export unmarshal_error: string } { expect_xml: "<IfaceComment><T1></T1><!--hi--><T2></T2></IfaceComment>", value: &IfaceComment { comment: nil }, unmarshal_only: true }, struct { export value: any, export expect_xml: string, export marshal_only: boolean, export marshal_error: string, export unmarshal_only: boolean, export unmarshal_error: string } { expect_xml: "<IfaceComment><T1></T1><T2></T2></IfaceComment>", value: &IfaceComment { comment: nil }, marshal_error: "xml: bad type for comment field of xml.IfaceComment" }, struct { export value: any, export expect_xml: string, export marshal_only: boolean, export marshal_error: string, export unmarshal_only: boolean, export unmarshal_error: string } { expect_xml: "<IfaceComment><T1></T1><T2></T2></IfaceComment>", value: &IfaceComment { comment: nil }, unmarshal_only: true }, struct { export value: any, export expect_xml: string, export marshal_only: boolean, export marshal_error: string, export unmarshal_only: boolean, export unmarshal_error: string } { expect_xml: "<DirectComment><T1></T1><!--hi--><T2></T2></DirectComment>", value: &DirectComment { comment: "hi" as string } }, struct { export value: any, export expect_xml: string, export marshal_only: boolean, export marshal_error: string, export unmarshal_only: boolean, export unmarshal_error: string } { expect_xml: "<DirectComment><T1></T1><T2></T2></DirectComment>", value: &DirectComment { comment: "" as string } }, struct { export value: any, export expect_xml: string, export marshal_only: boolean, export marshal_error: string, export unmarshal_only: boolean, export unmarshal_error: string } { expect_xml: "<IndirChardata><T1></T1>hi<T2></T2></IndirChardata>", value: &IndirChardata { chardata: stringptr("hi") } }, struct { export value: any, export expect_xml: string, export marshal_only: boolean, export marshal_error: string, export unmarshal_only: boolean, export unmarshal_error: string } { expect_xml: "<IndirChardata><T1></T1><![CDATA[hi]]><T2></T2></IndirChardata>", value: &IndirChardata { chardata: stringptr("hi") }, unmarshal_only: true }, struct { export value: any, export expect_xml: string, export marshal_only: boolean, export marshal_error: string, export unmarshal_only: boolean, export unmarshal_error: string } { expect_xml: "<IndirChardata><T1></T1><T2></T2></IndirChardata>", value: &IndirChardata { chardata: stringptr("") } }, struct { export value: any, export expect_xml: string, export marshal_only: boolean, export marshal_error: string, export unmarshal_only: boolean, export unmarshal_error: string } { expect_xml: "<IndirChardata><T1></T1><T2></T2></IndirChardata>", value: &IndirChardata { chardata: nil }, marshal_only: true }, struct { export value: any, export expect_xml: string, export marshal_only: boolean, export marshal_error: string, export unmarshal_only: boolean, export unmarshal_error: string } { expect_xml: "<IfaceChardata><T1></T1>hi<T2></T2></IfaceChardata>", value: &IfaceChardata { chardata: "hi" as string }, unmarshal_error: "cannot unmarshal into interface {}" }, struct { export value: any, export expect_xml: string, export marshal_only: boolean, export marshal_error: string, export unmarshal_only: boolean, export unmarshal_error: string } {
    expect_xml: "<IfaceChardata><T1></T1><![CDATA[hi]]><T2></T2></IfaceChardata>",
    value: &IfaceChardata { chardata: "hi" as string },
    unmarshal_only: true,
    unmarshal_error: "cannot unmarshal into interface {}",
}, struct { export value: any, export expect_xml: string, export marshal_only: boolean, export marshal_error: string, export unmarshal_only: boolean, export unmarshal_error: string } { expect_xml: "<IfaceChardata><T1></T1><T2></T2></IfaceChardata>", value: &IfaceChardata { chardata: "" as string }, unmarshal_error: "cannot unmarshal into interface {}" }, struct { export value: any, export expect_xml: string, export marshal_only: boolean, export marshal_error: string, export unmarshal_only: boolean, export unmarshal_error: string } { expect_xml: "<IfaceChardata><T1></T1><T2></T2></IfaceChardata>", value: &IfaceChardata { chardata: nil }, unmarshal_error: "cannot unmarshal into interface {}" }, struct { export value: any, export expect_xml: string, export marshal_only: boolean, export marshal_error: string, export unmarshal_only: boolean, export unmarshal_error: string } { expect_xml: "<DirectChardata><T1></T1>hi<T2></T2></DirectChardata>", value: &DirectChardata { chardata: "hi" as string } }, struct { export value: any, export expect_xml: string, export marshal_only: boolean, export marshal_error: string, export unmarshal_only: boolean, export unmarshal_error: string } { expect_xml: "<DirectChardata><T1></T1><![CDATA[hi]]><T2></T2></DirectChardata>", value: &DirectChardata { chardata: "hi" as string }, unmarshal_only: true }, struct { export value: any, export expect_xml: string, export marshal_only: boolean, export marshal_error: string, export unmarshal_only: boolean, export unmarshal_error: string } { expect_xml: "<DirectChardata><T1></T1><T2></T2></DirectChardata>", value: &DirectChardata { chardata: "" as string } }, struct { export value: any, export expect_xml: string, export marshal_only: boolean, export marshal_error: string, export unmarshal_only: boolean, export unmarshal_error: string } { expect_xml: "<IndirCDATA><T1></T1><![CDATA[hi]]><T2></T2></IndirCDATA>", value: &IndirCDATA { cdata: stringptr("hi") } }, struct { export value: any, export expect_xml: string, export marshal_only: boolean, export marshal_error: string, export unmarshal_only: boolean, export unmarshal_error: string } { expect_xml: "<IndirCDATA><T1></T1>hi<T2></T2></IndirCDATA>", value: &IndirCDATA { cdata: stringptr("hi") }, unmarshal_only: true }, struct { export value: any, export expect_xml: string, export marshal_only: boolean, export marshal_error: string, export unmarshal_only: boolean, export unmarshal_error: string } { expect_xml: "<IndirCDATA><T1></T1><T2></T2></IndirCDATA>", value: &IndirCDATA { cdata: stringptr("") } }, struct { export value: any, export expect_xml: string, export marshal_only: boolean, export marshal_error: string, export unmarshal_only: boolean, export unmarshal_error: string } { expect_xml: "<IndirCDATA><T1></T1><T2></T2></IndirCDATA>", value: &IndirCDATA { cdata: nil }, marshal_only: true }, struct { export value: any, export expect_xml: string, export marshal_only: boolean, export marshal_error: string, export unmarshal_only: boolean, export unmarshal_error: string } { expect_xml: "<IfaceCDATA><T1></T1><![CDATA[hi]]><T2></T2></IfaceCDATA>", value: &IfaceCDATA { cdata: "hi" as string }, unmarshal_error: "cannot unmarshal into interface {}" }, struct { export value: any, export expect_xml: string, export marshal_only: boolean, export marshal_error: string, export unmarshal_only: boolean, export unmarshal_error: string } {
    expect_xml: "<IfaceCDATA><T1></T1>hi<T2></T2></IfaceCDATA>",
    value: &IfaceCDATA { cdata: "hi" as string },
    unmarshal_only: true,
    unmarshal_error: "cannot unmarshal into interface {}",
}, struct { export value: any, export expect_xml: string, export marshal_only: boolean, export marshal_error: string, export unmarshal_only: boolean, export unmarshal_error: string } { expect_xml: "<IfaceCDATA><T1></T1><T2></T2></IfaceCDATA>", value: &IfaceCDATA { cdata: "" as string }, unmarshal_error: "cannot unmarshal into interface {}" }, struct { export value: any, export expect_xml: string, export marshal_only: boolean, export marshal_error: string, export unmarshal_only: boolean, export unmarshal_error: string } { expect_xml: "<IfaceCDATA><T1></T1><T2></T2></IfaceCDATA>", value: &IfaceCDATA { cdata: nil }, unmarshal_error: "cannot unmarshal into interface {}" }, struct { export value: any, export expect_xml: string, export marshal_only: boolean, export marshal_error: string, export unmarshal_only: boolean, export unmarshal_error: string } { expect_xml: "<DirectCDATA><T1></T1><![CDATA[hi]]><T2></T2></DirectCDATA>", value: &DirectCDATA { cdata: "hi" as string } }, struct { export value: any, export expect_xml: string, export marshal_only: boolean, export marshal_error: string, export unmarshal_only: boolean, export unmarshal_error: string } { expect_xml: "<DirectCDATA><T1></T1>hi<T2></T2></DirectCDATA>", value: &DirectCDATA { cdata: "hi" as string }, unmarshal_only: true }, struct { export value: any, export expect_xml: string, export marshal_only: boolean, export marshal_error: string, export unmarshal_only: boolean, export unmarshal_error: string } { expect_xml: "<DirectCDATA><T1></T1><T2></T2></DirectCDATA>", value: &DirectCDATA { cdata: "" as string } }, struct { export value: any, export expect_xml: string, export marshal_only: boolean, export marshal_error: string, export unmarshal_only: boolean, export unmarshal_error: string } { expect_xml: "<IndirInnerXML><T1></T1><hi/><T2></T2></IndirInnerXML>", value: &IndirInnerXML { inner_xml: stringptr("<hi/>") }, marshal_only: true }, struct { export value: any, export expect_xml: string, export marshal_only: boolean, export marshal_error: string, export unmarshal_only: boolean, export unmarshal_error: string } { expect_xml: "<IndirInnerXML><T1></T1><T2></T2></IndirInnerXML>", value: &IndirInnerXML { inner_xml: stringptr("") }, marshal_only: true }, struct { export value: any, export expect_xml: string, export marshal_only: boolean, export marshal_error: string, export unmarshal_only: boolean, export unmarshal_error: string } { expect_xml: "<IndirInnerXML><T1></T1><T2></T2></IndirInnerXML>", value: &IndirInnerXML { inner_xml: nil } }, struct { export value: any, export expect_xml: string, export marshal_only: boolean, export marshal_error: string, export unmarshal_only: boolean, export unmarshal_error: string } { expect_xml: "<IndirInnerXML><T1></T1><hi/><T2></T2></IndirInnerXML>", value: &IndirInnerXML { inner_xml: nil }, unmarshal_only: true }, struct { export value: any, export expect_xml: string, export marshal_only: boolean, export marshal_error: string, export unmarshal_only: boolean, export unmarshal_error: string } { expect_xml: "<IfaceInnerXML><T1></T1><hi/><T2></T2></IfaceInnerXML>", value: &IfaceInnerXML { inner_xml: "<hi/>" }, marshal_only: true }, struct { export value: any, export expect_xml: string, export marshal_only: boolean, export marshal_error: string, export unmarshal_only: boolean, export unmarshal_error: string } { expect_xml: "<IfaceInnerXML><T1></T1><hi/><T2></T2></IfaceInnerXML>", value: &IfaceInnerXML { inner_xml: nil }, unmarshal_only: true }, struct { export value: any, export expect_xml: string, export marshal_only: boolean, export marshal_error: string, export unmarshal_only: boolean, export unmarshal_error: string } { expect_xml: "<IfaceInnerXML><T1></T1><T2></T2></IfaceInnerXML>", value: &IfaceInnerXML { inner_xml: nil } }, struct { export value: any, export expect_xml: string, export marshal_only: boolean, export marshal_error: string, export unmarshal_only: boolean, export unmarshal_error: string } { expect_xml: "<IfaceInnerXML><T1></T1><T2></T2></IfaceInnerXML>", value: &IfaceInnerXML { inner_xml: nil }, unmarshal_only: true }, struct { export value: any, export expect_xml: string, export marshal_only: boolean, export marshal_error: string, export unmarshal_only: boolean, export unmarshal_error: string } { expect_xml: "<DirectInnerXML><T1></T1><hi/><T2></T2></DirectInnerXML>", value: &DirectInnerXML { inner_xml: "<hi/>" as string }, marshal_only: true }, struct { export value: any, export expect_xml: string, export marshal_only: boolean, export marshal_error: string, export unmarshal_only: boolean, export unmarshal_error: string } { expect_xml: "<DirectInnerXML><T1></T1><hi/><T2></T2></DirectInnerXML>", value: &DirectInnerXML { inner_xml: "<T1></T1><hi/><T2></T2>" as string }, unmarshal_only: true }, struct { export value: any, export expect_xml: string, export marshal_only: boolean, export marshal_error: string, export unmarshal_only: boolean, export unmarshal_error: string } { expect_xml: "<DirectInnerXML><T1></T1><T2></T2></DirectInnerXML>", value: &DirectInnerXML { inner_xml: "" as string }, marshal_only: true }, struct { export value: any, export expect_xml: string, export marshal_only: boolean, export marshal_error: string, export unmarshal_only: boolean, export unmarshal_error: string } { expect_xml: "<DirectInnerXML><T1></T1><T2></T2></DirectInnerXML>", value: &DirectInnerXML { inner_xml: "<T1></T1><T2></T2>" as string }, unmarshal_only: true }, struct { export value: any, export expect_xml: string, export marshal_only: boolean, export marshal_error: string, export unmarshal_only: boolean, export unmarshal_error: string } { expect_xml: "<IndirElement><T1></T1><Element>hi</Element><T2></T2></IndirElement>", value: &IndirElement { element: stringptr("hi") } }, struct { export value: any, export expect_xml: string, export marshal_only: boolean, export marshal_error: string, export unmarshal_only: boolean, export unmarshal_error: string } { expect_xml: "<IndirElement><T1></T1><Element></Element><T2></T2></IndirElement>", value: &IndirElement { element: stringptr("") } }, struct { export value: any, export expect_xml: string, export marshal_only: boolean, export marshal_error: string, export unmarshal_only: boolean, export unmarshal_error: string } { expect_xml: "<IndirElement><T1></T1><T2></T2></IndirElement>", value: &IndirElement { element: nil } }, struct { export value: any, export expect_xml: string, export marshal_only: boolean, export marshal_error: string, export unmarshal_only: boolean, export unmarshal_error: string } { expect_xml: "<IfaceElement><T1></T1><Element>hi</Element><T2></T2></IfaceElement>", value: &IfaceElement { element: "hi" }, marshal_only: true }, struct { export value: any, export expect_xml: string, export marshal_only: boolean, export marshal_error: string, export unmarshal_only: boolean, export unmarshal_error: string } { expect_xml: "<IfaceElement><T1></T1><Element>hi</Element><T2></T2></IfaceElement>", value: &IfaceElement { element: nil }, unmarshal_only: true }, struct { export value: any, export expect_xml: string, export marshal_only: boolean, export marshal_error: string, export unmarshal_only: boolean, export unmarshal_error: string } { expect_xml: "<IfaceElement><T1></T1><T2></T2></IfaceElement>", value: &IfaceElement { element: nil } }, struct { export value: any, export expect_xml: string, export marshal_only: boolean, export marshal_error: string, export unmarshal_only: boolean, export unmarshal_error: string } { expect_xml: "<IfaceElement><T1></T1><T2></T2></IfaceElement>", value: &IfaceElement { element: nil }, unmarshal_only: true }, struct { export value: any, export expect_xml: string, export marshal_only: boolean, export marshal_error: string, export unmarshal_only: boolean, export unmarshal_error: string } { expect_xml: "<DirectElement><T1></T1><Element>hi</Element><T2></T2></DirectElement>", value: &DirectElement { element: "hi" as string } }, struct { export value: any, export expect_xml: string, export marshal_only: boolean, export marshal_error: string, export unmarshal_only: boolean, export unmarshal_error: string } { expect_xml: "<DirectElement><T1></T1><Element></Element><T2></T2></DirectElement>", value: &DirectElement { element: "" as string } }, struct { export value: any, export expect_xml: string, export marshal_only: boolean, export marshal_error: string, export unmarshal_only: boolean, export unmarshal_error: string } { expect_xml: "<IndirOmitEmpty><T1></T1><OmitEmpty>hi</OmitEmpty><T2></T2></IndirOmitEmpty>", value: &IndirOmitEmpty { omit_empty: stringptr("hi") } }, struct { export value: any, export expect_xml: string, export marshal_only: boolean, export marshal_error: string, export unmarshal_only: boolean, export unmarshal_error: string } { expect_xml: "<IndirOmitEmpty><T1></T1><OmitEmpty></OmitEmpty><T2></T2></IndirOmitEmpty>", value: &IndirOmitEmpty { omit_empty: stringptr("") }, marshal_only: true }, struct { export value: any, export expect_xml: string, export marshal_only: boolean, export marshal_error: string, export unmarshal_only: boolean, export unmarshal_error: string } { expect_xml: "<IndirOmitEmpty><T1></T1><OmitEmpty></OmitEmpty><T2></T2></IndirOmitEmpty>", value: &IndirOmitEmpty { omit_empty: stringptr("") }, unmarshal_only: true }, struct { export value: any, export expect_xml: string, export marshal_only: boolean, export marshal_error: string, export unmarshal_only: boolean, export unmarshal_error: string } { expect_xml: "<IndirOmitEmpty><T1></T1><T2></T2></IndirOmitEmpty>", value: &IndirOmitEmpty { omit_empty: nil } }, struct { export value: any, export expect_xml: string, export marshal_only: boolean, export marshal_error: string, export unmarshal_only: boolean, export unmarshal_error: string } { expect_xml: "<IfaceOmitEmpty><T1></T1><OmitEmpty>hi</OmitEmpty><T2></T2></IfaceOmitEmpty>", value: &IfaceOmitEmpty { omit_empty: "hi" }, marshal_only: true }, struct { export value: any, export expect_xml: string, export marshal_only: boolean, export marshal_error: string, export unmarshal_only: boolean, export unmarshal_error: string } { expect_xml: "<IfaceOmitEmpty><T1></T1><OmitEmpty>hi</OmitEmpty><T2></T2></IfaceOmitEmpty>", value: &IfaceOmitEmpty { omit_empty: nil }, unmarshal_only: true }, struct { export value: any, export expect_xml: string, export marshal_only: boolean, export marshal_error: string, export unmarshal_only: boolean, export unmarshal_error: string } { expect_xml: "<IfaceOmitEmpty><T1></T1><T2></T2></IfaceOmitEmpty>", value: &IfaceOmitEmpty { omit_empty: nil } }, struct { export value: any, export expect_xml: string, export marshal_only: boolean, export marshal_error: string, export unmarshal_only: boolean, export unmarshal_error: string } { expect_xml: "<IfaceOmitEmpty><T1></T1><T2></T2></IfaceOmitEmpty>", value: &IfaceOmitEmpty { omit_empty: nil }, unmarshal_only: true }, struct { export value: any, export expect_xml: string, export marshal_only: boolean, export marshal_error: string, export unmarshal_only: boolean, export unmarshal_error: string } { expect_xml: "<DirectOmitEmpty><T1></T1><OmitEmpty>hi</OmitEmpty><T2></T2></DirectOmitEmpty>", value: &DirectOmitEmpty { omit_empty: "hi" as string } }, struct { export value: any, export expect_xml: string, export marshal_only: boolean, export marshal_error: string, export unmarshal_only: boolean, export unmarshal_error: string } { expect_xml: "<DirectOmitEmpty><T1></T1><T2></T2></DirectOmitEmpty>", value: &DirectOmitEmpty { omit_empty: "" as string } }, struct { export value: any, export expect_xml: string, export marshal_only: boolean, export marshal_error: string, export unmarshal_only: boolean, export unmarshal_error: string } { expect_xml: "<IndirAny><T1></T1><any>hi</any><T2></T2></IndirAny>", value: &IndirAny { any: stringptr("hi") } }, struct { export value: any, export expect_xml: string, export marshal_only: boolean, export marshal_error: string, export unmarshal_only: boolean, export unmarshal_error: string } { expect_xml: "<IndirAny><T1></T1><any></any><T2></T2></IndirAny>", value: &IndirAny { any: stringptr("") } }, struct { export value: any, export expect_xml: string, export marshal_only: boolean, export marshal_error: string, export unmarshal_only: boolean, export unmarshal_error: string } { expect_xml: "<IndirAny><T1></T1><T2></T2></IndirAny>", value: &IndirAny { any: nil } }, struct { export value: any, export expect_xml: string, export marshal_only: boolean, export marshal_error: string, export unmarshal_only: boolean, export unmarshal_error: string } { expect_xml: "<IfaceAny><T1></T1><any>hi</any><T2></T2></IfaceAny>", value: &IfaceAny { any: "hi" }, marshal_only: true }, struct { export value: any, export expect_xml: string, export marshal_only: boolean, export marshal_error: string, export unmarshal_only: boolean, export unmarshal_error: string } { expect_xml: "<IfaceAny><T1></T1><any>hi</any><T2></T2></IfaceAny>", value: &IfaceAny { any: nil }, unmarshal_only: true }, struct { export value: any, export expect_xml: string, export marshal_only: boolean, export marshal_error: string, export unmarshal_only: boolean, export unmarshal_error: string } { expect_xml: "<IfaceAny><T1></T1><T2></T2></IfaceAny>", value: &IfaceAny { any: nil } }, struct { export value: any, export expect_xml: string, export marshal_only: boolean, export marshal_error: string, export unmarshal_only: boolean, export unmarshal_error: string } { expect_xml: "<IfaceAny><T1></T1><T2></T2></IfaceAny>", value: &IfaceAny { any: nil }, unmarshal_only: true }, struct { export value: any, export expect_xml: string, export marshal_only: boolean, export marshal_error: string, export unmarshal_only: boolean, export unmarshal_error: string } { expect_xml: "<DirectAny><T1></T1><any>hi</any><T2></T2></DirectAny>", value: &DirectAny { any: "hi" as string } }, struct { export value: any, export expect_xml: string, export marshal_only: boolean, export marshal_error: string, export unmarshal_only: boolean, export unmarshal_error: string } { expect_xml: "<DirectAny><T1></T1><any></any><T2></T2></DirectAny>", value: &DirectAny { any: "" as string } }, struct { export value: any, export expect_xml: string, export marshal_only: boolean, export marshal_error: string, export unmarshal_only: boolean, export unmarshal_error: string } { expect_xml: "<IndirFoo><T1></T1><Foo>hi</Foo><T2></T2></IndirFoo>", value: &IndirAny { any: stringptr("hi") }, unmarshal_only: true }, struct { export value: any, export expect_xml: string, export marshal_only: boolean, export marshal_error: string, export unmarshal_only: boolean, export unmarshal_error: string } { expect_xml: "<IndirFoo><T1></T1><Foo></Foo><T2></T2></IndirFoo>", value: &IndirAny { any: stringptr("") }, unmarshal_only: true }, struct { export value: any, export expect_xml: string, export marshal_only: boolean, export marshal_error: string, export unmarshal_only: boolean, export unmarshal_error: string } { expect_xml: "<IndirFoo><T1></T1><T2></T2></IndirFoo>", value: &IndirAny { any: nil }, unmarshal_only: true }, struct { export value: any, export expect_xml: string, export marshal_only: boolean, export marshal_error: string, export unmarshal_only: boolean, export unmarshal_error: string } { expect_xml: "<IfaceFoo><T1></T1><Foo>hi</Foo><T2></T2></IfaceFoo>", value: &IfaceAny { any: nil }, unmarshal_only: true }, struct { export value: any, export expect_xml: string, export marshal_only: boolean, export marshal_error: string, export unmarshal_only: boolean, export unmarshal_error: string } { expect_xml: "<IfaceFoo><T1></T1><T2></T2></IfaceFoo>", value: &IfaceAny { any: nil }, unmarshal_only: true }, struct { export value: any, export expect_xml: string, export marshal_only: boolean, export marshal_error: string, export unmarshal_only: boolean, export unmarshal_error: string } { expect_xml: "<IfaceFoo><T1></T1><T2></T2></IfaceFoo>", value: &IfaceAny { any: nil }, unmarshal_only: true }, struct { export value: any, export expect_xml: string, export marshal_only: boolean, export marshal_error: string, export unmarshal_only: boolean, export unmarshal_error: string } { expect_xml: "<DirectFoo><T1></T1><Foo>hi</Foo><T2></T2></DirectFoo>", value: &DirectAny { any: "hi" as string }, unmarshal_only: true }, struct { export value: any, export expect_xml: string, export marshal_only: boolean, export marshal_error: string, export unmarshal_only: boolean, export unmarshal_error: string } { expect_xml: "<DirectFoo><T1></T1><Foo></Foo><T2></T2></DirectFoo>", value: &DirectAny { any: "" as string }, unmarshal_only: true }]

export function test_marshal(mutable t: &testing::T) {
    for (idx, test) in marshal_tests {
        if test.unmarshal_only {
            continue
        }
        t.run(fmt::sprintf("%d", idx), function(mutable t: &testing::T) {
            let (data, err) = marshal(test.value)
            if err != nil {
                if test.marshal_error == "" {
                    t.errorf("marshal(%#v): %s", test.value, err)
                    return
                }
                if not strings::contains(err.error(), test.marshal_error) {
                    t.errorf("marshal(%#v): %s, want %q", test.value, err, test.marshal_error)
                }
                return
            }
            if test.marshal_error != "" {
                t.errorf("Marshal succeeded, want error %q", test.marshal_error)
                return
            }
            {
                let got = data as string
                let want = test.expect_xml
                if got != want {
                    if strings::contains(want, "\n") {
                        t.errorf("marshal(%#v):\nHAVE:\n%s\nWANT:\n%s", test.value, got, want)
                    } else {
                        t.errorf("marshal(%#v):\nhave %#q\nwant %#q", test.value, got, want)
                    }
                }
            }
        })
    }
}

export struct AttrParent {
    export x: string `xml:"X>Y,attr"`,
}

export struct BadAttr {
    export name: {string: string} `xml:"name,attr"`,
}

let marshal_error_tests: [struct { export value: any, export err: string, export kind: reflect::Kind }] = [
    struct { export value: any, export err: string, export kind: reflect::Kind } { value: Channel<boolean>::new(), err: "xml: unsupported type: chan bool", kind: reflect::CHAN },
    struct { export value: any, export err: string, export kind: reflect::Kind } { value: ({string: string}) { "question": "What do you get when you multiply six by nine?", "answer": "42" }, err: "xml: unsupported type: map[string]string", kind: reflect::MAP },
    struct { export value: any, export err: string, export kind: reflect::Kind } { value: ({&Ship: boolean}) { nil: false }, err: "xml: unsupported type: map[*xml.Ship]bool", kind: reflect::MAP },
    struct { export value: any, export err: string, export kind: reflect::Kind } { value: &Domain { comment: "f--bar" as [byte] }, err: "xml: comments must not contain \"--\"" },
    struct { export value: any, export err: string, export kind: reflect::Kind } { value: &AttrParent {}, err: "xml: X>Y chain not valid with attr flag" },
    struct { export value: any, export err: string, export kind: reflect::Kind } { value: BadAttr { name: { "X": "Y" } }, err: "xml: unsupported type: map[string]string" }
]

let marshal_indent_tests: [struct { export value: any, export prefix: string, export indent: string, export expect_xml: string }] = [struct { export value: any, export prefix: string, export indent: string, export expect_xml: string } {
    value: &SecretAgent { handle: "007", identity: "James Bond", obfuscate: "<redacted/>" },
    prefix: "",
    indent: "\t",
    expect_xml: "<agent handle=\"007\">\n\t<Identity>James Bond</Identity><redacted/>\n</agent>",
}]

export function test_marshal_errors(mutable t: &testing::T) {
    for (idx, test) in marshal_error_tests {
        let (data, err) = marshal(test.value)
        if err == nil {
            t.errorf("#%d: marshal(%#v) = [success] %q, want error %v", idx, test.value, data, test.err)
            continue
        }
        if err.error() != test.err {
            t.errorf("#%d: marshal(%#v) = [error] %v, want %v", idx, test.value, err, test.err)
        }
        if test.kind != reflect::INVALID {
            {
                let kind = (assert_as<&UnsupportedTypeError>(err)).type.kind()
                if kind != test.kind {
                    t.errorf("#%d: marshal(%#v) = [error kind] %s, want %s", idx, test.value, kind, test.kind)
                }
            }
        }
    }
}

// Do invertibility testing on the various structures that we test
export function test_unmarshal(mutable t: &testing::T) {
    for (i, test) in marshal_tests {
        if test.marshal_only {
            continue
        }
        {
            let (_, ok) = try_as<&Plain>(test.value)
            if ok {
                continue
            }
        }
        if test.expect_xml == "<top>" + "<x><b xmlns=\"space\">b</b>" + "<b xmlns=\"space1\">b1</b></x>" + "</top>" {
            continue
        }
        let vt = reflect::type_of(test.value)
        let dest = reflect::new(vt.elem()).interface()
        let err = unmarshal(test.expect_xml as [byte], dest)
        t.run(fmt::sprintf("%d", i), function(mutable t: &testing::T) {
            when dest is {
                &Feed as fix => {
                    fix.author.inner_xml = ""
                    for i in 0..<fix.entry.length() {
                        fix.entry[i].author.inner_xml = ""
                    }
                }
            }
            if err != nil {
                if test.unmarshal_error == "" {
                    t.errorf("unmarshal(%#v): %s", test.expect_xml, err)
                    return
                }
                if not strings::contains(err.error(), test.unmarshal_error) {
                    t.errorf("unmarshal(%#v): %s, want %q", test.expect_xml, err, test.unmarshal_error)
                }
                return
            }
            {
                let got = dest
                let want = test.value
                if not reflect::deep_equal(got, want) {
                    t.errorf("unmarshal(%q):\nhave %#v\nwant %#v", test.expect_xml, got, want)
                }
            }
        })
    }
}

export function test_marshal_indent(mutable t: &testing::T) {
    for (i, test) in marshal_indent_tests {
        let (data, err) = marshal_indent(test.value, test.prefix, test.indent)
        if err != nil {
            t.errorf("#%d: Error: %s", i, err)
            continue
        }
        {
            let got = data as string
            let want = test.expect_xml
            if got != want {
                t.errorf("#%d: MarshalIndent:\nGot:%s\nWant:\n%s", i, got, want)
            }
        }
    }
}

struct LimitedBytesWriter {
    w: io::Writer `xml:"w"`,
    remain: integer `xml:"remain"`,
}

export function (mutable lw: &LimitedBytesWriter).write(mutable p: [byte]) -> (integer, Error) {
    let mutable n: integer = 0
    let mutable err: Error = nil
    if lw.remain <= 0 {
        println("error")
        return (0, errors::new("write limit hit"))
    }
    if p.length() > lw.remain {
        p = p[..<lw.remain]
        (n, _) = lw.w.write(p)
        lw.remain = 0
        return (n, errors::new("write limit hit"))
    }
    (n, err) = lw.w.write(p)
    lw.remain -= n
    return (n, err)
}

export function test_marshal_write_errors(mutable t: &testing::T) {
    let mutable buf = bytes::Buffer {}
    const WRITE_CAP = 1024
    let w = &LimitedBytesWriter { w: &buf, remain: WRITE_CAP }
    let mutable enc = new_encoder(w)
    let mutable err: Error = nil
    let mutable i: integer = 0
    const N = 4000
    {
        i = 1
        while i <= N {
            err = enc.encode(&Passenger { name: ["Alice", "Bob"], weight: 5 })
            if err != nil {
                break
            }
            i += 1
        }
    }
    if err == nil {
        t.error("expected an error")
    }
    if i == N {
        t.errorf("expected to fail before the end")
    }
    if buf.len() != WRITE_CAP {
        t.errorf("buf.Len() = %d; want %d", buf.len(), WRITE_CAP)
    }
}

export function test_marshal_write_io_errors(mutable t: &testing::T) {
    let mutable enc = new_encoder(ErrWriter {})
    let expect_err = "unwritable"
    let err = enc.encode(&Passenger {})
    if err == nil or err.error() != expect_err {
        t.errorf("EscapeTest = [error] %v, want %v", err, expect_err)
    }
}

export function test_marshal_flush(mutable t: &testing::T) {
    let mutable buf = strings::Builder {}
    let mutable enc = new_encoder(&buf)
    {
        let err = enc.encode_token("hello world" as CharData)
        if err != nil {
            t.fatalf("enc.EncodeToken: %v", err)
        }
    }
    if buf.len() > 0 {
        t.fatalf("enc.EncodeToken caused actual write: %q", buf.string())
    }
    {
        let err = enc.flush()
        if err != nil {
            t.fatalf("enc.Flush: %v", err)
        }
    }
    if buf.string() != "hello world" {
        t.fatalf("after enc.Flush, buf.String() = %q, want %q", buf.string(), "hello world")
    }
}

export function benchmark_marshal(mutable b: &testing::B) {
    b.report_allocs()
    b.run_parallel(function(mutable pb: &testing::PB) {
        while pb.next() {
            marshal(atom_value)
        }
    })
}

export function benchmark_unmarshal(mutable b: &testing::B) {
    b.report_allocs()
    let xml = atom_xml as [byte]
    b.run_parallel(function(mutable pb: &testing::PB) {
        while pb.next() {
            unmarshal(xml, &Feed {})
        }
    })
}

// golang.org/issue/6556
export function test_struct_pointer_marshal(mutable t: &testing::T) {
    struct A {
        export xml_name: string `xml:"a"`,
        export b: [any] `xml:"B"`,
    }
    struct C {
        export xml_name: Name,
        export value: string `xml:"value"`,
    }
    let mutable a = &A {}
    a.b = a.b.appending(&C { xml_name: Name { local: "c" }, value: "x" })
    let (b, mutable err) = marshal(a)
    if err != nil {
        t.fatal(err)
    }
    {
        let x = b as string
        if x != "<a><c><value>x</value></c></a>" {
            t.fatal(x)
        }
    }
    let mutable v = A {}
    err = unmarshal(b, &v)
    if err != nil {
        t.fatal(err)
    }
}

let encode_token_tests: [struct { desc: string, toks: [Token], want: string, err: string }] = [struct { desc: string, toks: [Token], want: string, err: string } { desc: "start element with name space", toks: [StartElement { name: Name { space: "space", local: "local" }, attr: nil }], want: "<local xmlns=\"space\">" }, struct { desc: string, toks: [Token], want: string, err: string } { desc: "start element with no name", toks: [StartElement { name: Name { space: "space", local: "" }, attr: nil }], err: "xml: start tag with no name" }, struct { desc: string, toks: [Token], want: string, err: string } { desc: "end element with no name", toks: [EndElement { name: Name { space: "space", local: "" } }], err: "xml: end tag with no name" }, struct { desc: string, toks: [Token], want: string, err: string } { desc: "char data", toks: ["foo" as CharData], want: "foo" }, struct { desc: string, toks: [Token], want: string, err: string } { desc: "char data with escaped chars", toks: [" \t\n" as CharData], want: " &#x9;\n" }, struct { desc: string, toks: [Token], want: string, err: string } { desc: "comment", toks: ["foo" as Comment], want: "<!--foo-->" }, struct { desc: string, toks: [Token], want: string, err: string } { desc: "comment with invalid content", toks: ["foo-->" as Comment], err: "xml: EncodeToken of Comment containing --> marker" }, struct { desc: string, toks: [Token], want: string, err: string } { desc: "proc instruction", toks: [ProcInst { target: "Target", inst: "Instruction" as [byte] }], want: "<?Target Instruction?>" }, struct { desc: string, toks: [Token], want: string, err: string } { desc: "proc instruction with empty target", toks: [ProcInst { target: "", inst: "Instruction" as [byte] }], err: "xml: EncodeToken of ProcInst with invalid Target" }, struct { desc: string, toks: [Token], want: string, err: string } { desc: "proc instruction with bad content", toks: [ProcInst { target: "", inst: "Instruction?>" as [byte] }], err: "xml: EncodeToken of ProcInst with invalid Target" }, struct { desc: string, toks: [Token], want: string, err: string } { desc: "directive", toks: ["foo" as Directive], want: "<!foo>" }, struct { desc: string, toks: [Token], want: string, err: string } { desc: "more complex directive", toks: ["DOCTYPE doc [ <!ELEMENT doc '>'> <!-- com>ment --> ]" as Directive], want: "<!DOCTYPE doc [ <!ELEMENT doc '>'> <!-- com>ment --> ]>" }, struct { desc: string, toks: [Token], want: string, err: string } { desc: "directive instruction with bad name", toks: ["foo>" as Directive], err: "xml: EncodeToken of Directive containing wrong < or > markers" }, struct { desc: string, toks: [Token], want: string, err: string } { desc: "end tag without start tag", toks: [EndElement { name: Name { space: "foo", local: "bar" } }], err: "xml: end tag </bar> without start tag" }, struct { desc: string, toks: [Token], want: string, err: string } {
    desc: "mismatching end tag local name",
    toks: [StartElement { name: Name { space: "", local: "foo" }, attr: nil }, EndElement { name: Name { space: "", local: "bar" } }],
    err: "xml: end tag </bar> does not match start tag <foo>",
    want: "<foo>",
}, struct { desc: string, toks: [Token], want: string, err: string } {
    desc: "mismatching end tag namespace",
    toks: [StartElement { name: Name { space: "space", local: "foo" }, attr: nil }, EndElement { name: Name { space: "another", local: "foo" } }],
    err: "xml: end tag </foo> in namespace another does not match start tag <foo> in namespace space",
    want: "<foo xmlns=\"space\">",
}, struct { desc: string, toks: [Token], want: string, err: string } { desc: "start element with explicit namespace", toks: [StartElement { name: Name { space: "space", local: "local" }, attr: [Attr { name: Name { space: "xmlns", local: "x" }, value: "space" }, Attr { name: Name { space: "space", local: "foo" }, value: "value" }] }], want: "<local xmlns=\"space\" xmlns:_xmlns=\"xmlns\" _xmlns:x=\"space\" xmlns:space=\"space\" space:foo=\"value\">" }, struct { desc: string, toks: [Token], want: string, err: string } { desc: "start element with explicit namespace and colliding prefix", toks: [StartElement { name: Name { space: "space", local: "local" }, attr: [Attr { name: Name { space: "xmlns", local: "x" }, value: "space" }, Attr { name: Name { space: "space", local: "foo" }, value: "value" }, Attr { name: Name { space: "x", local: "bar" }, value: "other" }] }], want: "<local xmlns=\"space\" xmlns:_xmlns=\"xmlns\" _xmlns:x=\"space\" xmlns:space=\"space\" space:foo=\"value\" xmlns:x=\"x\" x:bar=\"other\">" }, struct { desc: string, toks: [Token], want: string, err: string } { desc: "start element using previously defined namespace", toks: [StartElement { name: Name { space: "", local: "local" }, attr: [Attr { name: Name { space: "xmlns", local: "x" }, value: "space" }] }, StartElement { name: Name { space: "space", local: "foo" }, attr: [Attr { name: Name { space: "space", local: "x" }, value: "y" }] }], want: "<local xmlns:_xmlns=\"xmlns\" _xmlns:x=\"space\"><foo xmlns=\"space\" xmlns:space=\"space\" space:x=\"y\">" }, struct { desc: string, toks: [Token], want: string, err: string } { desc: "nested name space with same prefix", toks: [
    StartElement { name: Name { space: "", local: "foo" }, attr: [Attr { name: Name { space: "xmlns", local: "x" }, value: "space1" }] },
    StartElement { name: Name { space: "", local: "foo" }, attr: [Attr { name: Name { space: "xmlns", local: "x" }, value: "space2" }] },
    StartElement { name: Name { space: "", local: "foo" }, attr: [Attr { name: Name { space: "space1", local: "a" }, value: "space1 value" }, Attr { name: Name { space: "space2", local: "b" }, value: "space2 value" }] },
    EndElement { name: Name { space: "", local: "foo" } },
    EndElement { name: Name { space: "", local: "foo" } },
    StartElement { name: Name { space: "", local: "foo" }, attr: [Attr { name: Name { space: "space1", local: "a" }, value: "space1 value" }, Attr { name: Name { space: "space2", local: "b" }, value: "space2 value" }] }
], want: "<foo xmlns:_xmlns=\"xmlns\" _xmlns:x=\"space1\"><foo _xmlns:x=\"space2\"><foo xmlns:space1=\"space1\" space1:a=\"space1 value\" xmlns:space2=\"space2\" space2:b=\"space2 value\"></foo></foo><foo xmlns:space1=\"space1\" space1:a=\"space1 value\" xmlns:space2=\"space2\" space2:b=\"space2 value\">" }, struct { desc: string, toks: [Token], want: string, err: string } { desc: "start element defining several prefixes for the same name space", toks: [StartElement { name: Name { space: "space", local: "foo" }, attr: [Attr { name: Name { space: "xmlns", local: "a" }, value: "space" }, Attr { name: Name { space: "xmlns", local: "b" }, value: "space" }, Attr { name: Name { space: "space", local: "x" }, value: "value" }] }], want: "<foo xmlns=\"space\" xmlns:_xmlns=\"xmlns\" _xmlns:a=\"space\" _xmlns:b=\"space\" xmlns:space=\"space\" space:x=\"value\">" }, struct { desc: string, toks: [Token], want: string, err: string } { desc: "nested element redefines name space", toks: [StartElement { name: Name { space: "", local: "foo" }, attr: [Attr { name: Name { space: "xmlns", local: "x" }, value: "space" }] }, StartElement { name: Name { space: "space", local: "foo" }, attr: [Attr { name: Name { space: "xmlns", local: "y" }, value: "space" }, Attr { name: Name { space: "space", local: "a" }, value: "value" }] }], want: "<foo xmlns:_xmlns=\"xmlns\" _xmlns:x=\"space\"><foo xmlns=\"space\" _xmlns:y=\"space\" xmlns:space=\"space\" space:a=\"value\">" }, struct { desc: string, toks: [Token], want: string, err: string } { desc: "nested element creates alias for default name space", toks: [StartElement { name: Name { space: "space", local: "foo" }, attr: [Attr { name: Name { space: "", local: "xmlns" }, value: "space" }] }, StartElement { name: Name { space: "space", local: "foo" }, attr: [Attr { name: Name { space: "xmlns", local: "y" }, value: "space" }, Attr { name: Name { space: "space", local: "a" }, value: "value" }] }], want: "<foo xmlns=\"space\" xmlns=\"space\"><foo xmlns=\"space\" xmlns:_xmlns=\"xmlns\" _xmlns:y=\"space\" xmlns:space=\"space\" space:a=\"value\">" }, struct { desc: string, toks: [Token], want: string, err: string } { desc: "nested element defines default name space with existing prefix", toks: [StartElement { name: Name { space: "", local: "foo" }, attr: [Attr { name: Name { space: "xmlns", local: "x" }, value: "space" }] }, StartElement { name: Name { space: "space", local: "foo" }, attr: [Attr { name: Name { space: "", local: "xmlns" }, value: "space" }, Attr { name: Name { space: "space", local: "a" }, value: "value" }] }], want: "<foo xmlns:_xmlns=\"xmlns\" _xmlns:x=\"space\"><foo xmlns=\"space\" xmlns=\"space\" xmlns:space=\"space\" space:a=\"value\">" }, struct { desc: string, toks: [Token], want: string, err: string } { desc: "nested element uses empty attribute name space when default ns defined", toks: [StartElement { name: Name { space: "space", local: "foo" }, attr: [Attr { name: Name { space: "", local: "xmlns" }, value: "space" }] }, StartElement { name: Name { space: "space", local: "foo" }, attr: [Attr { name: Name { space: "", local: "attr" }, value: "value" }] }], want: "<foo xmlns=\"space\" xmlns=\"space\"><foo xmlns=\"space\" attr=\"value\">" }, struct { desc: string, toks: [Token], want: string, err: string } { desc: "redefine xmlns", toks: [StartElement { name: Name { space: "", local: "foo" }, attr: [Attr { name: Name { space: "foo", local: "xmlns" }, value: "space" }] }], want: "<foo xmlns:foo=\"foo\" foo:xmlns=\"space\">" }, struct { desc: string, toks: [Token], want: string, err: string } { desc: "xmlns with explicit name space #1", toks: [StartElement { name: Name { space: "space", local: "foo" }, attr: [Attr { name: Name { space: "xml", local: "xmlns" }, value: "space" }] }], want: "<foo xmlns=\"space\" xmlns:_xml=\"xml\" _xml:xmlns=\"space\">" }, struct { desc: string, toks: [Token], want: string, err: string } { desc: "xmlns with explicit name space #2", toks: [StartElement { name: Name { space: "space", local: "foo" }, attr: [Attr { name: Name { space: XML_URL, local: "xmlns" }, value: "space" }] }], want: "<foo xmlns=\"space\" xml:xmlns=\"space\">" }, struct { desc: string, toks: [Token], want: string, err: string } { desc: "empty name space declaration is ignored", toks: [StartElement { name: Name { space: "", local: "foo" }, attr: [Attr { name: Name { space: "xmlns", local: "foo" }, value: "" }] }], want: "<foo xmlns:_xmlns=\"xmlns\" _xmlns:foo=\"\">" }, struct { desc: string, toks: [Token], want: string, err: string } { desc: "attribute with no name is ignored", toks: [StartElement { name: Name { space: "", local: "foo" }, attr: [Attr { name: Name { space: "", local: "" }, value: "value" }] }], want: "<foo>" }, struct { desc: string, toks: [Token], want: string, err: string } { desc: "namespace URL with non-valid name", toks: [StartElement { name: Name { space: "/34", local: "foo" }, attr: [Attr { name: Name { space: "/34", local: "x" }, value: "value" }] }], want: "<foo xmlns=\"/34\" xmlns:_=\"/34\" _:x=\"value\">" }, struct { desc: string, toks: [Token], want: string, err: string } { desc: "nested element resets default namespace to empty", toks: [StartElement { name: Name { space: "space", local: "foo" }, attr: [Attr { name: Name { space: "", local: "xmlns" }, value: "space" }] }, StartElement { name: Name { space: "", local: "foo" }, attr: [Attr { name: Name { space: "", local: "xmlns" }, value: "" }, Attr { name: Name { space: "", local: "x" }, value: "value" }, Attr { name: Name { space: "space", local: "x" }, value: "value" }] }], want: "<foo xmlns=\"space\" xmlns=\"space\"><foo xmlns=\"\" x=\"value\" xmlns:space=\"space\" space:x=\"value\">" }, struct { desc: string, toks: [Token], want: string, err: string } { desc: "nested element requires empty default name space", toks: [StartElement { name: Name { space: "space", local: "foo" }, attr: [Attr { name: Name { space: "", local: "xmlns" }, value: "space" }] }, StartElement { name: Name { space: "", local: "foo" }, attr: nil }], want: "<foo xmlns=\"space\" xmlns=\"space\"><foo>" }, struct { desc: string, toks: [Token], want: string, err: string } { desc: "attribute uses name space from xmlns", toks: [StartElement { name: Name { space: "some/space", local: "foo" }, attr: [Attr { name: Name { space: "", local: "attr" }, value: "value" }, Attr { name: Name { space: "some/space", local: "other" }, value: "other value" }] }], want: "<foo xmlns=\"some/space\" attr=\"value\" xmlns:space=\"some/space\" space:other=\"other value\">" }, struct { desc: string, toks: [Token], want: string, err: string } { desc: "default name space should not be used by attributes", toks: [StartElement { name: Name { space: "space", local: "foo" }, attr: [Attr { name: Name { space: "", local: "xmlns" }, value: "space" }, Attr { name: Name { space: "xmlns", local: "bar" }, value: "space" }, Attr { name: Name { space: "space", local: "baz" }, value: "foo" }] }, StartElement { name: Name { space: "space", local: "baz" }, attr: nil }, EndElement { name: Name { space: "space", local: "baz" } }, EndElement { name: Name { space: "space", local: "foo" } }], want: "<foo xmlns=\"space\" xmlns=\"space\" xmlns:_xmlns=\"xmlns\" _xmlns:bar=\"space\" xmlns:space=\"space\" space:baz=\"foo\"><baz xmlns=\"space\"></baz></foo>" }, struct { desc: string, toks: [Token], want: string, err: string } { desc: "default name space not used by attributes, not explicitly defined", toks: [StartElement { name: Name { space: "space", local: "foo" }, attr: [Attr { name: Name { space: "", local: "xmlns" }, value: "space" }, Attr { name: Name { space: "space", local: "baz" }, value: "foo" }] }, StartElement { name: Name { space: "space", local: "baz" }, attr: nil }, EndElement { name: Name { space: "space", local: "baz" } }, EndElement { name: Name { space: "space", local: "foo" } }], want: "<foo xmlns=\"space\" xmlns=\"space\" xmlns:space=\"space\" space:baz=\"foo\"><baz xmlns=\"space\"></baz></foo>" }, struct { desc: string, toks: [Token], want: string, err: string } { desc: "impossible xmlns declaration", toks: [StartElement { name: Name { space: "", local: "foo" }, attr: [Attr { name: Name { space: "", local: "xmlns" }, value: "space" }] }, StartElement { name: Name { space: "space", local: "bar" }, attr: [Attr { name: Name { space: "space", local: "attr" }, value: "value" }] }], want: "<foo xmlns=\"space\"><bar xmlns=\"space\" xmlns:space=\"space\" space:attr=\"value\">" }, struct { desc: string, toks: [Token], want: string, err: string } { desc: "reserved namespace prefix -- all lower case", toks: [StartElement { name: Name { space: "", local: "foo" }, attr: [Attr { name: Name { space: "http://www.w3.org/2001/xmlSchema-instance", local: "nil" }, value: "true" }] }], want: "<foo xmlns:_xmlSchema-instance=\"http://www.w3.org/2001/xmlSchema-instance\" _xmlSchema-instance:nil=\"true\">" }, struct { desc: string, toks: [Token], want: string, err: string } { desc: "reserved namespace prefix -- all upper case", toks: [StartElement { name: Name { space: "", local: "foo" }, attr: [Attr { name: Name { space: "http://www.w3.org/2001/XMLSchema-instance", local: "nil" }, value: "true" }] }], want: "<foo xmlns:_XMLSchema-instance=\"http://www.w3.org/2001/XMLSchema-instance\" _XMLSchema-instance:nil=\"true\">" }, struct { desc: string, toks: [Token], want: string, err: string } { desc: "reserved namespace prefix -- all mixed case", toks: [StartElement { name: Name { space: "", local: "foo" }, attr: [Attr { name: Name { space: "http://www.w3.org/2001/XmLSchema-instance", local: "nil" }, value: "true" }] }], want: "<foo xmlns:_XmLSchema-instance=\"http://www.w3.org/2001/XmLSchema-instance\" _XmLSchema-instance:nil=\"true\">" }]

export function test_encode_token(mutable t: &testing::T) {
    label 'loop:
    for (i, tt) in encode_token_tests {
        let mutable buf = strings::Builder {}
        let mutable enc = new_encoder(&buf)
        let mutable err: Error = nil
        for (j, tok) in tt.toks {
            err = enc.encode_token(tok)
            if err != nil and j < tt.toks.length() - 1 {
                t.errorf("#%d %s token #%d: %v", i, tt.desc, j, err)
                continue 'loop
            }
        }
        let errorf = function(f: string, a: [any]...) {
            t.errorf("#%d %s token #%d:%s", i, tt.desc, tt.toks.length() - 1, fmt::sprintf(f, a...))
        }
        when {
            tt.err != "" and err == nil => {
                errorf(" expected error; got none")
                continue
            }
            tt.err == "" and err != nil => {
                errorf(" got error: %v", err)
                continue
            }
            tt.err != "" and err != nil and tt.err != err.error() => {
                errorf(" error mismatch; got %v, want %v", err, tt.err)
                continue
            }
        }
        {
            let err = enc.flush()
            if err != nil {
                errorf(" %v", err)
                continue
            }
        }
        {
            let got = buf.string()
            if got != tt.want {
                errorf("\ngot  %v\nwant %v", got, tt.want)
                continue
            }
        }
    }
}

export function test_proc_inst_encode_token(mutable t: &testing::T) {
    let mutable buf = bytes::Buffer {}
    let mutable enc = new_encoder(&buf)
    {
        let err = enc.encode_token(ProcInst { target: "xml", inst: "Instruction" as [byte] })
        if err != nil {
            t.fatalf("enc.EncodeToken: expected to be able to encode xml target ProcInst as first token, %s", err)
        }
    }
    {
        let err = enc.encode_token(ProcInst { target: "Target", inst: "Instruction" as [byte] })
        if err != nil {
            t.fatalf("enc.EncodeToken: expected to be able to add non-xml target ProcInst")
        }
    }
    {
        let err = enc.encode_token(ProcInst { target: "xml", inst: "Instruction" as [byte] })
        if err == nil {
            t.fatalf("enc.EncodeToken: expected to not be allowed to encode xml target ProcInst when not first token")
        }
    }
}

export function test_decode_encode(mutable t: &testing::T) {
    let mutable in = bytes::Buffer {}
    let mutable out = bytes::Buffer {}
    in.write_string("<?xml version=\"1.0\" encoding=\"UTF-8\"?>\n<?Target Instruction?>\n<root>\n</root>\n")
    let mutable dec = new_decoder(&in)
    let mutable enc = new_encoder(&out)
    {
        let (mutable tok, mutable err) = dec.token()
        while err == nil {
            err = enc.encode_token(tok)
            if err != nil {
                t.fatalf("enc.EncodeToken: Unable to encode token (%#v), %v", tok, err)
            }
            (tok, err) = dec.token()
        }
    }
}

// Issue 9796. Used to fail with GORACE="halt_on_error=1" -race.
export function test_race9796(t: &testing::T) {
    struct A {}
    struct B {
        export c: [A] `xml:"X>Y"`,
    }
    let mutable wg = sync::WaitGroup {}
    {
        let mutable i = 0
        while i < 2 {
            wg.add(1)
            concurrently { function() {
                marshal(B { c: [A {}] })
                wg.done()
            }() }
            i += 1
        }
    }
    wg.wait()
}

export function test_is_valid_directive(mutable t: &testing::T) {
    let test_ok = [
        "<>", "< < > >", "<!DOCTYPE '<' '>' '>' <!--nothing-->>",
        "<!DOCTYPE doc [ <!ELEMENT doc ANY> <!ELEMENT doc ANY> ]>",
        "<!DOCTYPE doc [ <!ELEMENT doc \"ANY> '<' <!E\" LEMENT '>' doc ANY> ]>",
        "<!DOCTYPE doc <!-- just>>>> a < comment --> [ <!ITEM anything> ] >"
    ]
    let test_ko = [
        "<", ">", "<!--", "-->", "< > > < < >", "<!dummy <!-- > -->", "<!DOCTYPE doc '>",
        "<!DOCTYPE doc '>'", "<!DOCTYPE doc <!--comment>"
    ]
    for s in test_ok {
        if not is_valid_directive(s as Directive) {
            t.errorf("Directive %q is expected to be valid", s)
        }
    }
    for s in test_ko {
        if is_valid_directive(s as Directive) {
            t.errorf("Directive %q is expected to be invalid", s)
        }
    }
}

// Issue 11719. EncodeToken used to silently eat tokens with an invalid type.
export function test_simple_use_of_encode_token(mutable t: &testing::T) {
    let mutable buf = strings::Builder {}
    let mutable enc = new_encoder(&buf)
    {
        let err = enc.encode_token(&StartElement { name: Name { space: "", local: "object1" } })
        if err == nil {
            t.errorf("enc.EncodeToken: pointer type should be rejected")
        }
    }
    {
        let err = enc.encode_token(&EndElement { name: Name { space: "", local: "object1" } })
        if err == nil {
            t.errorf("enc.EncodeToken: pointer type should be rejected")
        }
    }
    {
        let err = enc.encode_token(StartElement { name: Name { space: "", local: "object2" } })
        if err != nil {
            t.errorf("enc.EncodeToken: StartElement %s", err)
        }
    }
    {
        let err = enc.encode_token(EndElement { name: Name { space: "", local: "object2" } })
        if err != nil {
            t.errorf("enc.EncodeToken: EndElement %s", err)
        }
    }
    {
        let err = enc.encode_token(Universe {})
        if err == nil {
            t.errorf("enc.EncodeToken: invalid type not caught")
        }
    }
    {
        let err = enc.flush()
        if err != nil {
            t.errorf("enc.Flush: %s", err)
        }
    }
    if buf.len() == 0 {
        t.errorf("enc.EncodeToken: empty buffer")
    }
    let want = "<object2></object2>"
    if buf.string() != want {
        t.errorf("enc.EncodeToken: expected %q; got %q", want, buf.string())
    }
}

// Issue 16158. Decoder.unmarshalAttr ignores the return value of copyValue.
export function test_issue16158(mutable t: &testing::T) {
    const DATA = "<foo b=\"HELLOWORLD\"></foo>"
    let err = unmarshal(DATA as [byte], &struct { export b: byte `xml:"b,attr,omitempty"` } {})
    if err == nil {
        t.errorf("Unmarshal: expected error, got nil")
    }
}

export struct InvalidXMLName {
    export xml_name: Name `xml:"error"`,
    export type: struct { export xml_name: Name `xml:"type,attr"` } `xml:"Type"`,
}

export function test_invalid_xml_name(mutable t: &testing::T) {
    let mutable buf = bytes::Buffer {}
    let mutable enc = new_encoder(&buf)
    {
        let err = enc.encode(InvalidXMLName {})
        if err == nil {
            t.error("unexpected success")
        } else {
            {
                let want = "invalid tag"
                if not strings::contains(err.error(), want) {
                    t.errorf("error %q does not contain %q", err, want)
                }
            }
        }
    }
}

// Issue 50164. Crash on zero value XML attribute.
export struct LayerOne {
    export xml_name: Name `xml:"l1"`,
    export value: &float `xml:"value,omitempty"`,
    export &LayerTwo `xml:",omitempty"`,
}

export struct LayerTwo {
    export value_two: &integer `xml:"value_two,attr,omitempty"`,
}

export function test_marshal_zero_value(mutable t: &testing::T) {
    let proof_xml = "<l1><value>1.2345</value></l1>"
    let mutable l1 = LayerOne {}
    let mutable err = unmarshal(proof_xml as [byte], &l1)
    if err != nil {
        t.fatalf("unmarshal XML error: %v", err)
    }
    let want = 1.2345 as float
    let got = *l1.value
    if got != want {
        t.fatalf("unexpected unmarshal result, want %f but got %f", want, got)
    }
    let (another_xml, _re_0_1) = marshal(l1)
    err = _re_0_1
    if err != nil {
        t.fatalf("marshal XML error: %v", err)
    }
    if another_xml as string != proof_xml {
        t.fatalf("unexpected unmarshal result, want %q but got %q", proof_xml, another_xml)
    }
}

let close_tests: [struct { desc: string, toks: [Token], want: string, err: string }] = [struct { desc: string, toks: [Token], want: string, err: string } {
    desc: "unclosed start element",
    toks: [StartElement { name: Name { space: "", local: "foo" }, attr: nil }],
    want: "<foo>",
    err: "unclosed tag <foo>",
}, struct { desc: string, toks: [Token], want: string, err: string } { desc: "closed element", toks: [StartElement { name: Name { space: "", local: "foo" }, attr: nil }, EndElement { name: Name { space: "", local: "foo" } }], want: "<foo></foo>" }, struct { desc: string, toks: [Token], want: string, err: string } { desc: "directive", toks: ["foo" as Directive], want: "<!foo>" }]

export function test_close(mutable t: &testing::T) {
    for tt in close_tests {
        t.run(tt.desc, function(mutable t: &testing::T) {
            let mutable out = strings::Builder {}
            let mutable enc = new_encoder(&out)
            for (j, tok) in tt.toks {
                {
                    let err = enc.encode_token(tok)
                    if err != nil {
                        t.fatalf("token #%d: %v", j, err)
                    }
                }
            }
            let err = enc.close()
            when {
                tt.err != "" and err == nil => {
                    t.error(" expected error; got none")
                }
                tt.err == "" and err != nil => {
                    t.errorf(" got error: %v", err)
                }
                tt.err != "" and err != nil and tt.err != err.error() => {
                    t.errorf(" error mismatch; got %v, want %v", err, tt.err)
                }
            }
            {
                let got = out.string()
                if got != tt.want {
                    t.errorf("\ngot  %v\nwant %v", got, tt.want)
                }
            }
            t.log(enc.p.closed)
            {
                let err = enc.encode_token("foo" as Directive)
                if err == nil {
                    t.errorf("unexpected success when encoding after Close")
                }
            }
        })
    }
}

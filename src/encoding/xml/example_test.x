// Copyright 2012 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// X 0.0.2 — src/encoding/xml/example_test.x
module xml_test

import encoding.xml
import fmt
import os

export function example_marshal_indent() {
    struct Address {
        export city: string `xml:"City"`,
        export state: string `xml:"State"`,
    }
    struct Person {
        export xml_name: xml::Name `xml:"person"`,
        export id: integer `xml:"id,attr"`,
        export first_name: string `xml:"name>first"`,
        export last_name: string `xml:"name>last"`,
        export age: integer `xml:"age"`,
        export height: float32 `xml:"height,omitempty"`,
        export married: boolean `xml:"Married"`,
        export Address,
        export comment: string `xml:",comment"`,
    }
    let mutable v = &Person { id: 13, first_name: "John", last_name: "Doe", age: 42 }
    v.comment = " Need more details. "
    v.Address = Address { city: "Hanga Roa", state: "Easter Island" }
    let (output, err) = xml::marshal_indent(v, "  ", "    ")
    if err != nil {
        fmt::printf("error: %v\n", err)
    }
    os::stdout.write(output)
}

export function example_encoder() {
    struct Address {
        export city: string `xml:"City"`,
        export state: string `xml:"State"`,
    }
    struct Person {
        export xml_name: xml::Name `xml:"person"`,
        export id: integer `xml:"id,attr"`,
        export first_name: string `xml:"name>first"`,
        export last_name: string `xml:"name>last"`,
        export age: integer `xml:"age"`,
        export height: float32 `xml:"height,omitempty"`,
        export married: boolean `xml:"Married"`,
        export Address,
        export comment: string `xml:",comment"`,
    }
    let mutable v = &Person { id: 13, first_name: "John", last_name: "Doe", age: 42 }
    v.comment = " Need more details. "
    v.Address = Address { city: "Hanga Roa", state: "Easter Island" }
    let mutable enc = xml::new_encoder(os::stdout)
    enc.indent("  ", "    ")
    {
        let err = enc.encode(v)
        if err != nil {
            fmt::printf("error: %v\n", err)
        }
    }
}

// This example demonstrates unmarshaling an XML excerpt into a value with
// some preset fields. Note that the Phone field isn't modified and that
// the XML <Company> element is ignored. Also, the Groups field is assigned
// considering the element path provided in its tag.
export function example_unmarshal() {
    struct Email {
        export where: string `xml:"where,attr"`,
        export addr: string `xml:"Addr"`,
    }
    struct Address {
        export city: string `xml:"City"`,
        export state: string `xml:"State"`,
    }
    struct Result {
        export xml_name: xml::Name `xml:"Person"`,
        export name: string `xml:"FullName"`,
        export phone: string `xml:"Phone"`,
        export email: [Email] `xml:"Email"`,
        export groups: [string] `xml:"Group>Value"`,
        export Address,
    }
    let mutable v = Result { name: "none", phone: "none" }
    let data = "\n\t\t<Person>\n\t\t\t<FullName>Grace R. Emlin</FullName>\n\t\t\t<Company>Example Inc.</Company>\n\t\t\t<Email where=\"home\">\n\t\t\t\t<Addr>gre@example.com</Addr>\n\t\t\t</Email>\n\t\t\t<Email where='work'>\n\t\t\t\t<Addr>gre@work.com</Addr>\n\t\t\t</Email>\n\t\t\t<Group>\n\t\t\t\t<Value>Friends</Value>\n\t\t\t\t<Value>Squash</Value>\n\t\t\t</Group>\n\t\t\t<City>Hanga Roa</City>\n\t\t\t<State>Easter Island</State>\n\t\t</Person>\n\t"
    let err = xml::unmarshal(data as [byte], &v)
    if err != nil {
        fmt::printf("error: %v", err)
        return
    }
    fmt::printf("XMLName: %#v\n", v.xml_name)
    fmt::printf("Name: %q\n", v.name)
    fmt::printf("Phone: %q\n", v.phone)
    fmt::printf("Email: %v\n", v.email)
    fmt::printf("Groups: %v\n", v.groups)
    fmt::printf("Address: %v\n", v.Address)
}

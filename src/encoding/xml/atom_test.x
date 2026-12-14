// Copyright 2011 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// Translated from go1.27.5 src/encoding/xml/atom_test.go
module xml

import time

let atom_value = &Feed {
    xml_name: Name { space: "http://www.w3.org/2005/Atom", local: "feed" },
    title: "Example Feed",
    link: [Link { href: "http://example.org/" }],
    updated: parse_time("2003-12-13T18:30:02Z"),
    author: Person { name: "John Doe" },
    id: "urn:uuid:60a76c80-d399-11d9-b93C-0003939e0af6",
    entry: [Entry {
        title: "Atom-Powered Robots Run Amok",
        link: [Link { href: "http://example.org/2003/12/13/atom03" }],
        id: "urn:uuid:1225c695-cfb8-4ebb-aaaa-80da344efa6a",
        updated: parse_time("2003-12-13T18:30:02Z"),
        summary: new_text("Some text."),
    }],
}

let atom_xml = "" + "<feed xmlns=\"http://www.w3.org/2005/Atom\" updated=\"2003-12-13T18:30:02Z\">" + "<title>Example Feed</title>" + "<id>urn:uuid:60a76c80-d399-11d9-b93C-0003939e0af6</id>" + "<link href=\"http://example.org/\"></link>" + "<author><name>John Doe</name><uri></uri><email></email></author>" + "<entry>" + "<title>Atom-Powered Robots Run Amok</title>" + "<id>urn:uuid:1225c695-cfb8-4ebb-aaaa-80da344efa6a</id>" + "<link href=\"http://example.org/2003/12/13/atom03\"></link>" + "<updated>2003-12-13T18:30:02Z</updated>" + "<author><name></name><uri></uri><email></email></author>" + "<summary>Some text.</summary>" + "</entry>" + "</feed>"

export function parse_time(str: string) -> time::Time {
    let (t, err) = time::parse(time::RFC3339, str)
    if err != nil {
        panic(err)
    }
    return t
}

export function new_text(text: string) -> Text {
    return Text { body: text }
}

// Copyright 2011 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.
//x:build goexperiment.jsonv2

// X 0.0.3 — src/encoding/json/v2_example_test.x
module json_test

import bytes
import fmt
import io
import log
import os
import strings
import encoding.json

export function example_marshal() {
    struct ColorGroup {
        export id: integer `json:"ID"`,
        export name: string `json:"Name"`,
        export colors: [string] `json:"Colors"`,
    }
    let group = ColorGroup { id: 1, name: "Reds", colors: ["Crimson", "Red", "Ruby", "Maroon"] }
    let (b, err) = json::marshal(group)
    if err != nil {
        fmt::println("error:", err)
    }
    os::stdout.write(b)
}

export function example_unmarshal() {
    let json_blob = "[\n\t{\"Name\": \"Platypus\", \"Order\": \"Monotremata\"},\n\t{\"Name\": \"Quoll\",    \"Order\": \"Dasyuromorphia\"}\n]" as [byte]
    struct Animal {
        export name: string `json:"Name"`,
        export order: string `json:"Order"`,
    }
    let mutable animals: [Animal] = nil
    let err = json::unmarshal(json_blob, &animals)
    if err != nil {
        fmt::println("error:", err)
    }
    fmt::printf("%+v", animals)
}

// This example uses a Decoder to decode a stream of distinct JSON values.
export function example_decoder() {
    const JSON_STREAM = "\n\t{\"Name\": \"Ed\", \"Text\": \"Knock knock.\"}\n\t{\"Name\": \"Sam\", \"Text\": \"Who's there?\"}\n\t{\"Name\": \"Ed\", \"Text\": \"Go fmt.\"}\n\t{\"Name\": \"Sam\", \"Text\": \"Go fmt who?\"}\n\t{\"Name\": \"Ed\", \"Text\": \"Go fmt yourself!\"}\n"
    struct Message {
        export name: string `json:"Name"`,
        export text: string `json:"Text"`,
    }
    let mutable dec = json::new_decoder(strings::new_reader(JSON_STREAM))
    loop {
        let mutable m = Message {}
        {
            let err = dec.decode(&m)
            if err == io::eof {
                break
            } else if err != nil {
                log::fatal(err)
            }
        }
        fmt::printf("%s: %s\n", m.name, m.text)
    }
}

// This example uses a Decoder to decode a stream of distinct JSON values.
export function example_decoder_token() {
    const JSON_STREAM = "\n\t{\"Message\": \"Hello\", \"Array\": [1, 2, 3], \"Null\": null, \"Number\": 1.234}\n"
    let mutable dec = json::new_decoder(strings::new_reader(JSON_STREAM))
    loop {
        let (t, err) = dec.token()
        if err == io::eof {
            break
        }
        if err != nil {
            log::fatal(err)
        }
        fmt::printf("%T: %v", t, t)
        if dec.more() {
            fmt::printf(" (more)")
        }
        fmt::printf("\n")
    }
}

// This example uses a Decoder to decode a streaming array of JSON objects.
export function example_decoder_decode_stream() {
    const JSON_STREAM = "\n\t[\n\t\t{\"Name\": \"Ed\", \"Text\": \"Knock knock.\"},\n\t\t{\"Name\": \"Sam\", \"Text\": \"Who's there?\"},\n\t\t{\"Name\": \"Ed\", \"Text\": \"Go fmt.\"},\n\t\t{\"Name\": \"Sam\", \"Text\": \"Go fmt who?\"},\n\t\t{\"Name\": \"Ed\", \"Text\": \"Go fmt yourself!\"}\n\t]\n"
    struct Message {
        export name: string `json:"Name"`,
        export text: string `json:"Text"`,
    }
    let mutable dec = json::new_decoder(strings::new_reader(JSON_STREAM))
    let (mutable t, mutable err) = dec.token()
    if err != nil {
        log::fatal(err)
    }
    fmt::printf("%T: %v\n", t, t)
    while dec.more() {
        let mutable m = Message {}
        let err = dec.decode(&m)
        if err != nil {
            log::fatal(err)
        }
        fmt::printf("%v: %v\n", m.name, m.text)
    }
    (t, err) = dec.token()
    if err != nil {
        log::fatal(err)
    }
    fmt::printf("%T: %v\n", t, t)
}

// This example uses RawMessage to delay parsing part of a JSON message.
export function example_raw_message_unmarshal() {
    struct Color {
        export space: string `json:"Space"`,
        export point: json::RawMessage `json:"Point"`,
    }
    struct RGB {
        export r: uint8 `json:"R"`,
        export g: uint8 `json:"G"`,
        export b: uint8 `json:"B"`,
    }
    struct YCbCr {
        export y: uint8 `json:"Y"`,
        export cb: int8 `json:"Cb"`,
        export cr: int8 `json:"Cr"`,
    }
    let j = "[\n\t{\"Space\": \"YCbCr\", \"Point\": {\"Y\": 255, \"Cb\": 0, \"Cr\": -10}},\n\t{\"Space\": \"RGB\",   \"Point\": {\"R\": 98, \"G\": 218, \"B\": 255}}\n]" as [byte]
    let mutable colors: [Color] = nil
    let err = json::unmarshal(j, &colors)
    if err != nil {
        log::fatalln("error:", err)
    }
    for c in colors {
        let mutable dst: any = nil
        when c.space is {
            "RGB" => {
                dst = &RGB {}
            }
            "YCbCr" => {
                dst = &YCbCr {}
            }
        }
        let err = json::unmarshal(c.point, dst)
        if err != nil {
            log::fatalln("error:", err)
        }
        fmt::println(c.space, dst)
    }
}

// This example uses RawMessage to use a precomputed JSON during marshal.
export function example_raw_message_marshal() {
    let mutable h = "{\"precomputed\": true}" as json::RawMessage
    let mutable c = struct { export header: &json::RawMessage `json:"header"`, export body: string `json:"body"` } { header: &h, body: "Hello Gophers!" }
    let (b, err) = json::marshal_indent(&c, "", "\t")
    if err != nil {
        fmt::println("error:", err)
    }
    os::stdout.write(b)
}

export function example_indent() {
    struct Road {
        export name: string `json:"Name"`,
        export number: integer `json:"Number"`,
    }
    let roads: [Road] = [Road { name: "Diamond Fork", number: 29 }, Road { name: "Sheep Creek", number: 51 }]
    let (b, err) = json::marshal(roads)
    if err != nil {
        log::fatal(err)
    }
    let mutable out = bytes::Buffer {}
    json::indent(&out, b, "=", "\t")
    out.write_to(os::stdout)
}

export function example_marshal_indent() {
    let data: {string: integer} = { "a": 1, "b": 2 }
    let (b, err) = json::marshal_indent(data, "<prefix>", "<indent>")
    if err != nil {
        log::fatal(err)
    }
    fmt::println(b as string)
}

export function example_valid() {
    let good_json = "{\"example\": 1}"
    let bad_json = "{\"example\":2:]}}"
    fmt::println(json::valid(good_json as [byte]), json::valid(bad_json as [byte]))
}

export function example_html_escape() {
    let mutable out = bytes::Buffer {}
    json::html_escape(&out, "{\"Name\":\"<b>HTML content</b>\"}" as [byte])
    out.write_to(os::stdout)
}

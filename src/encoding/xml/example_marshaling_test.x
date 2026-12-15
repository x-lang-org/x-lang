// Copyright 2018 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// X 0.0.2 — src/encoding/xml/example_marshaling_test.x
module xml_test

import encoding.xml
import fmt
import log
import strings

export type Animal = integer

export const UNKNOWN: Animal = 0

export const GOPHER: Animal = 1

export const ZEBRA: Animal = 2

export function (mutable a: &Animal).unmarshal_xml(mutable d: &xml::Decoder, mutable start: xml::StartElement) -> Error {
    let mutable s: string = ""
    {
        let err = d.decode_element(&s, &start)
        if err != nil {
            return err
        }
    }
    when strings::to_lower(s) is {
        "gopher" => {
            *a = GOPHER
        }
        "zebra" => {
            *a = ZEBRA
        }
        _ => {
            *a = UNKNOWN
        }
    }
    return nil
}

export function (a: Animal).marshal_xml(mutable e: &xml::Encoder, start: xml::StartElement) -> Error {
    let mutable s: string = ""
    when a is {
        GOPHER => {
            s = "gopher"
        }
        ZEBRA => {
            s = "zebra"
        }
        _ => {
            s = "unknown"
        }
    }
    return e.encode_element(s, start)
}

export function example_custom_marshal_xml() {
    let blob = "\n\t<animals>\n\t\t<animal>gopher</animal>\n\t\t<animal>armadillo</animal>\n\t\t<animal>zebra</animal>\n\t\t<animal>unknown</animal>\n\t\t<animal>gopher</animal>\n\t\t<animal>bee</animal>\n\t\t<animal>gopher</animal>\n\t\t<animal>zebra</animal>\n\t</animals>"
    let mutable zoo: struct { export animals: [Animal] `xml:"animal"` } = struct { export animals: [Animal] "xml:\"animal\"" } {}
    {
        let err = xml::unmarshal(blob as [byte], &zoo)
        if err != nil {
            log::fatal(err)
        }
    }
    let mutable census = ({Animal: integer})::new()
    for animal in zoo.animals {
        census[animal] += 1
    }
    fmt::printf("Zoo Census:\n* Gophers: %d\n* Zebras:  %d\n* Unknown: %d\n", census[GOPHER], census[ZEBRA], census[UNKNOWN])
}

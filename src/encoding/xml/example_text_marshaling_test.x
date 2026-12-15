// Copyright 2018 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// X 0.0.2 — src/encoding/xml/example_text_marshaling_test.x
module xml_test

import encoding.xml
import fmt
import log
import strings

export type Size = integer

export const UNRECOGNIZED: Size = 0

export const SMALL: Size = 1

export const LARGE: Size = 2

export function (mutable s: &Size).unmarshal_text(text: [byte]) -> Error {
    when strings::to_lower(text as string) is {
        "small" => {
            *s = SMALL
        }
        "large" => {
            *s = LARGE
        }
        _ => {
            *s = UNRECOGNIZED
        }
    }
    return nil
}

export function (s: Size).marshal_text() -> ([byte], Error) {
    let mutable name: string = ""
    when s is {
        SMALL => {
            name = "small"
        }
        LARGE => {
            name = "large"
        }
        _ => {
            name = "unrecognized"
        }
    }
    return (name as [byte], nil)
}

export function example_text_marshal_xml() {
    let blob = "\n\t<sizes>\n\t\t<size>small</size>\n\t\t<size>regular</size>\n\t\t<size>large</size>\n\t\t<size>unrecognized</size>\n\t\t<size>small</size>\n\t\t<size>normal</size>\n\t\t<size>small</size>\n\t\t<size>large</size>\n\t</sizes>"
    let mutable inventory: struct { export sizes: [Size] `xml:"size"` } = struct { export sizes: [Size] "xml:\"size\"" } {}
    {
        let err = xml::unmarshal(blob as [byte], &inventory)
        if err != nil {
            log::fatal(err)
        }
    }
    let mutable counts = ({Size: integer})::new()
    for size in inventory.sizes {
        counts[size] += 1
    }
    fmt::printf("Inventory Counts:\n* Small:        %d\n* Large:        %d\n* Unrecognized: %d\n", counts[SMALL], counts[LARGE], counts[UNRECOGNIZED])
}

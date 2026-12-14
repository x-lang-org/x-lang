// Copyright 2018 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.
//go:build goexperiment.jsonv2

// Translated from go1.27.5 src/encoding/json/v2_example_text_marshaling_test.go
module json_test

import fmt
import log
import strings
import encoding.json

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

export function example_text_marshal_json() {
    let blob = "[\"small\",\"regular\",\"large\",\"unrecognized\",\"small\",\"normal\",\"small\",\"large\"]"
    let mutable inventory: [Size] = nil
    {
        let err = json::unmarshal(blob as [byte], &inventory)
        if err != nil {
            log::fatal(err)
        }
    }
    let mutable counts = ({Size: integer})::new()
    for size in inventory {
        counts[size] += 1
    }
    fmt::printf("Inventory Counts:\n* Small:        %d\n* Large:        %d\n* Unrecognized: %d\n", counts[SMALL], counts[LARGE], counts[UNRECOGNIZED])
}

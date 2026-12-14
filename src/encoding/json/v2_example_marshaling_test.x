// Copyright 2016 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.
//go:build goexperiment.jsonv2

// Translated from go1.27.5 src/encoding/json/v2_example_marshaling_test.go
module json_test

import fmt
import log
import strings
import encoding.json

export type Animal = integer

export const UNKNOWN: Animal = 0

export const GOPHER: Animal = 1

export const ZEBRA: Animal = 2

export function (mutable a: &Animal).unmarshal_json(b: [byte]) -> Error {
    let mutable s: string = ""
    {
        let err = json::unmarshal(b, &s)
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

export function (a: Animal).marshal_json() -> ([byte], Error) {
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
    return json::marshal(s)
}

export function example_custom_marshal_json() {
    let blob = "[\"gopher\",\"armadillo\",\"zebra\",\"unknown\",\"gopher\",\"bee\",\"gopher\",\"zebra\"]"
    let mutable zoo: [Animal] = nil
    {
        let err = json::unmarshal(blob as [byte], &zoo)
        if err != nil {
            log::fatal(err)
        }
    }
    let mutable census = ({Animal: integer})::new()
    for animal in zoo {
        census[animal] += 1
    }
    fmt::printf("Zoo Census:\n* Gophers: %d\n* Zebras:  %d\n* Unknown: %d\n", census[GOPHER], census[ZEBRA], census[UNKNOWN])
}

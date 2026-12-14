// run
// Copyright 2021 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// X 0.0.1 — test/typeparam/issue47713.x
module main

import encoding
import fmt

export interface Seralizable extends encoding::BinaryMarshaler, encoding::BinaryUnmarshaler {}

export type SerDeString = string

export function (mutable s: &SerDeString).unmarshal_binary(in: [byte]) -> Error {
    *s = in as SerDeString
    return nil
}

export function (s: SerDeString).marshal_binary() -> ([byte], Error) {
    return (s as [byte], nil)
}

export struct GenericSerializable<T: Seralizable> {
    export key: string,
    export value: T,
}

export function (g: GenericSerializable<T>).send() {
    let (out, err) = g.value.marshal_binary()
    if err != nil {
        panic("bad")
    }
    let mutable newval: SerDeString = ""
    newval.unmarshal_binary(out)
    fmt::printf("Sent %s\n", newval)
}

function main() {
    let mutable val = "asdf" as SerDeString
    let x = GenericSerializable<&SerDeString> { value: &val }
    x.send()
}

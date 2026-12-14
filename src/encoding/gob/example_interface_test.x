// Copyright 2013 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// Translated from go1.27.5 src/encoding/gob/example_interface_test.go
module gob_test

import bytes
import encoding.gob
import fmt
import log
import math

export struct Point {
    export x: integer,
    export y: integer,
}

export function (p: Point).hypotenuse() -> float {
    return math::hypot(p.x as float, p.y as float)
}

export interface Pythagoras {
    function hypotenuse() -> float
}

// This example shows how to encode an interface value. The key
// distinction from regular types is to register the concrete type that
// implements the interface.
export function example_interface() {
    let mutable network = bytes::Buffer {}
    gob::register(Point {})
    let enc = gob::new_encoder(&network)
    {
        let mutable i = 1
        while i <= 3 {
            interface_encode(enc, Point { x: 3 * i, y: 4 * i })
            i += 1
        }
    }
    let dec = gob::new_decoder(&network)
    {
        let mutable i = 1
        while i <= 3 {
            let result = interface_decode(dec)
            fmt::println(result.hypotenuse())
            i += 1
        }
    }
}

// interface_encode encodes the interface value into the encoder.
function interface_encode(mutable enc: &gob::Encoder, mutable p: Pythagoras) {
    let err = enc.encode(&p)
    if err != nil {
        log::fatal("encode:", err)
    }
}

// interface_decode decodes the next interface value from the stream and returns it.
function interface_decode(mutable dec: &gob::Decoder) -> Pythagoras {
    let mutable p: Pythagoras = nil
    let err = dec.decode(&p)
    if err != nil {
        log::fatal("decode:", err)
    }
    return p
}

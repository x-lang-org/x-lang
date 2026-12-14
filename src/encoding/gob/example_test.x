// Copyright 2013 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// Translated from go1.27.5 src/encoding/gob/example_test.go
module gob_test

import bytes
import encoding.gob
import fmt
import log

export struct P {
    export x: integer,
    export y: integer,
    export z: integer,
    export name: string,
}

export struct Q {
    export x: &int32,
    export y: &int32,
    export name: string,
}

// This example shows the basic usage of the package: Create an encoder,
// transmit some values, receive them with a decoder.
export function example_basic() {
    let mutable network = bytes::Buffer {}
    let mutable enc = gob::new_encoder(&network)
    let mutable dec = gob::new_decoder(&network)
    let mutable err = enc.encode(P { x: 3, y: 4, z: 5, name: "Pythagoras" })
    if err != nil {
        log::fatal("encode error:", err)
    }
    err = enc.encode(P { x: 1782, y: 1841, z: 1922, name: "Treehouse" })
    if err != nil {
        log::fatal("encode error:", err)
    }
    let mutable q = Q {}
    err = dec.decode(&q)
    if err != nil {
        log::fatal("decode error 1:", err)
    }
    fmt::printf("%q: {%d, %d}\n", q.name, *q.x, *q.y)
    err = dec.decode(&q)
    if err != nil {
        log::fatal("decode error 2:", err)
    }
    fmt::printf("%q: {%d, %d}\n", q.name, *q.x, *q.y)
}

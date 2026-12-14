// Copyright 2013 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// Translated from go1.27.5 src/encoding/gob/example_encdec_test.go
module gob_test

import bytes
import encoding.gob
import fmt
import log

// The Vector type has unexported fields, which the package cannot access.
// We therefore write a BinaryMarshal/BinaryUnmarshal method pair to allow us
// to send and receive the type with the gob package. These interfaces are
// defined in the "encoding" package.
// We could equivalently use the locally defined GobEncode/GobDecoder
// interfaces.
export struct Vector {
    x: integer,
    y: integer,
    z: integer,
}

export function (v: Vector).marshal_binary() -> ([byte], Error) {
    let mutable b = bytes::Buffer {}
    fmt::fprintln(&b, v.x, v.y, v.z)
    return (b.bytes(), nil)
}

// Vector.unmarshal_binary modifies the receiver so it must take a pointer receiver.
export function (mutable v: &Vector).unmarshal_binary(data: [byte]) -> Error {
    let b = bytes::new_buffer(data)
    let (_, err) = fmt::fscanln(b, &v.x, &v.y, &v.z)
    return err
}

// This example transmits a value that implements the custom encoding and decoding methods.
export function example_encode_decode() {
    let mutable network = bytes::Buffer {}
    let mutable enc = gob::new_encoder(&network)
    let mutable err = enc.encode(Vector { x: 3, y: 4, z: 5 })
    if err != nil {
        log::fatal("encode:", err)
    }
    let mutable dec = gob::new_decoder(&network)
    let mutable v = Vector {}
    err = dec.decode(&v)
    if err != nil {
        log::fatal("decode:", err)
    }
    fmt::println(v)
}

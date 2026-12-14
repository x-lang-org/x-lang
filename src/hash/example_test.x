// Copyright 2017 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// Translated from go1.27.5 src/hash/example_test.go
module hash_test

import bytes
import crypto.sha256
import encoding
import fmt
import log

export function example_binary_marshaler() {
    const INPUT1 = "The tunneling gopher digs downwards, "
    const INPUT2 = "unaware of what he will find."
    let first = sha256::new()
    first.write(INPUT1 as [byte])
    let (marshaler, mutable ok) = try_as<encoding::BinaryMarshaler>(first)
    if not ok {
        log::fatal("first does not implement encoding.BinaryMarshaler")
    }
    let (state, err) = marshaler.marshal_binary()
    if err != nil {
        log::fatal("unable to marshal hash:", err)
    }
    let second = sha256::new()
    let mutable unmarshaler: encoding::BinaryUnmarshaler = nil
    (unmarshaler, ok) = try_as<encoding::BinaryUnmarshaler>(second)
    if not ok {
        log::fatal("second does not implement encoding.BinaryUnmarshaler")
    }
    {
        let err = unmarshaler.unmarshal_binary(state)
        if err != nil {
            log::fatal("unable to unmarshal hash:", err)
        }
    }
    first.write(INPUT2 as [byte])
    second.write(INPUT2 as [byte])
    fmt::printf("%x\n", first.sum(nil))
    fmt::println(bytes::equal(first.sum(nil), second.sum(nil)))
}

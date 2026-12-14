// Copyright 2012 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.
// Keep in sync with ../base32/example_test.go.

// Translated from go1.27.5 src/encoding/base64/example_test.go
module base64_test

import encoding.base64
import fmt
import os

export function example() {
    let msg = "Hello, 世界"
    let encoded = base64::std_encoding.encode_to_string(msg as [byte])
    fmt::println(encoded)
    let (decoded, err) = base64::std_encoding.decode_string(encoded)
    if err != nil {
        fmt::println("decode error:", err)
        return
    }
    fmt::println(decoded as string)
}

export function example_encoding_encode_to_string() {
    let data = "any + old & data" as [byte]
    let str = base64::std_encoding.encode_to_string(data)
    fmt::println(str)
}

export function example_encoding_encode() {
    let data = "Hello, world!" as [byte]
    let dst = ([byte])::with_length(base64::std_encoding.encoded_len(data.length()))
    base64::std_encoding.encode(dst, data)
    fmt::println(dst as string)
}

export function example_encoding_decode_string() {
    let str = "c29tZSBkYXRhIHdpdGggACBhbmQg77u/"
    let (data, err) = base64::std_encoding.decode_string(str)
    if err != nil {
        fmt::println("error:", err)
        return
    }
    fmt::printf("%q\n", data)
}

export function example_encoding_decode() {
    let str = "SGVsbG8sIHdvcmxkIQ=="
    let mutable dst = ([byte])::with_length(base64::std_encoding.decoded_len(str.length()))
    let (n, err) = base64::std_encoding.decode(dst, str as [byte])
    if err != nil {
        fmt::println("decode error:", err)
        return
    }
    dst = dst[..<n]
    fmt::printf("%q\n", dst)
}

export function example_new_encoder() {
    let input = "foo\x00bar" as [byte]
    let encoder = base64::new_encoder(base64::std_encoding, os::stdout)
    encoder.write(input)
    encoder.close()
}

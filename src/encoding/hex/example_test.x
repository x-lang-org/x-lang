// Copyright 2016 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// Translated from go1.27.5 src/encoding/hex/example_test.go
module hex_test

import encoding.hex
import fmt
import log
import os

export function example_encode() {
    let src = "Hello Gopher!" as [byte]
    let dst = ([byte])::with_length(hex::encoded_len(src.length()))
    hex::encode(dst, src)
    fmt::printf("%s\n", dst)
}

export function example_decode() {
    let src = "48656c6c6f20476f7068657221" as [byte]
    let dst = ([byte])::with_length(hex::decoded_len(src.length()))
    let (n, err) = hex::decode(dst, src)
    if err != nil {
        log::fatal(err)
    }
    fmt::printf("%s\n", dst[..<n])
}

export function example_decode_string() {
    const S = "48656c6c6f20476f7068657221"
    let (decoded, err) = hex::decode_string(S)
    if err != nil {
        log::fatal(err)
    }
    fmt::printf("%s\n", decoded)
}

export function example_dump() {
    let content = "Go is an open source programming language." as [byte]
    fmt::printf("%s", hex::dump(content))
}

export function example_dumper() {
    let lines = ["Go is an open source programming language.", "\n", "We encourage all Go users to subscribe to golang-announce."]
    let stdout_dumper = hex::dumper(os::stdout)
    defer stdout_dumper.close()
    for line in lines {
        stdout_dumper.write(line as [byte])
    }
}

export function example_encode_to_string() {
    let src = "Hello" as [byte]
    let encoded_str = hex::encode_to_string(src)
    fmt::printf("%s\n", encoded_str)
}

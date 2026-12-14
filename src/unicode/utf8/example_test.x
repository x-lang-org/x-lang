// Copyright 2013 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// Translated from go1.27.5 src/unicode/utf8/example_test.go
module utf8_test

import fmt
import unicode.utf8

export function example_decode_last_rune() {
    let mutable b = "Hello, 世界" as [byte]
    while b.length() > 0 {
        let (r, size) = utf8::decode_last_rune(b)
        fmt::printf("%c %v\n", r, size)
        b = b[..<b.length() - size]
    }
}

export function example_decode_last_rune_in_string() {
    let mutable str = "Hello, 世界"
    while str.length() > 0 {
        let (r, size) = utf8::decode_last_rune_in_string(str)
        fmt::printf("%c %v\n", r, size)
        str = str[..<str.length() - size]
    }
}

export function example_decode_rune() {
    let mutable b = "Hello, 世界" as [byte]
    while b.length() > 0 {
        let (r, size) = utf8::decode_rune(b)
        fmt::printf("%c %v\n", r, size)
        b = b[size..]
    }
}

export function example_decode_rune_in_string() {
    let mutable str = "Hello, 世界"
    while str.length() > 0 {
        let (r, size) = utf8::decode_rune_in_string(str)
        fmt::printf("%c %v\n", r, size)
        str = str[size..]
    }
}

export function example_encode_rune() {
    let r = '世'
    let buf = ([byte])::with_length(3)
    let n = utf8::encode_rune(buf, r)
    fmt::println(buf)
    fmt::println(n)
}

export function example_encode_rune_out_of_range() {
    let runes: [character] = [-1, 0x110000, utf8::RUNE_ERROR]
    for (i, c) in runes {
        let buf = ([byte])::with_length(3)
        let size = utf8::encode_rune(buf, c)
        fmt::printf("%d: %d %[2]s %d\n", i, buf, size)
    }
}

export function example_full_rune() {
    let buf: [byte] = [228, 184, 150]
    fmt::println(utf8::full_rune(buf))
    fmt::println(utf8::full_rune(buf[..<2]))
}

export function example_full_rune_in_string() {
    let str = "世"
    fmt::println(utf8::full_rune_in_string(str))
    fmt::println(utf8::full_rune_in_string(str[..<2]))
}

export function example_rune_count() {
    let buf = "Hello, 世界" as [byte]
    fmt::println("bytes =", buf.length())
    fmt::println("runes =", utf8::rune_count(buf))
}

export function example_rune_count_in_string() {
    let str = "Hello, 世界"
    fmt::println("bytes =", str.length())
    fmt::println("runes =", utf8::rune_count_in_string(str))
}

export function example_rune_len() {
    fmt::println(utf8::rune_len('a'))
    fmt::println(utf8::rune_len('界'))
}

export function example_rune_start() {
    let buf = "a界" as [byte]
    fmt::println(utf8::rune_start(buf[0]))
    fmt::println(utf8::rune_start(buf[1]))
    fmt::println(utf8::rune_start(buf[2]))
}

export function example_valid() {
    let valid = "Hello, 世界" as [byte]
    let invalid: [byte] = [0xff, 0xfe, 0xfd]
    fmt::println(utf8::valid(valid))
    fmt::println(utf8::valid(invalid))
}

export function example_valid_rune() {
    let valid = 'a'
    let invalid = 0xfffffff as character
    fmt::println(utf8::valid_rune(valid))
    fmt::println(utf8::valid_rune(invalid))
}

export function example_valid_string() {
    let valid = "Hello, 世界"
    let invalid = [0xff, 0xfe, 0xfd] as string
    fmt::println(utf8::valid_string(valid))
    fmt::println(utf8::valid_string(invalid))
}

export function example_append_rune() {
    let buf1 = utf8::append_rune(nil, 0x10000)
    let buf2 = utf8::append_rune("init" as [byte], 0x10000)
    fmt::println(buf1 as string)
    fmt::println(buf2 as string)
}

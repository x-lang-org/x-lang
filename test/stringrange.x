// run
// Copyright 2009 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.
// Test range over strings.

// X 0.0.1 — test/stringrange.x
module main

import fmt
import os
import unicode.utf8

function main() {
    let s = "\000\123\x00\xca\xFE\u0123\ubabe\U0000babe\U0010FFFFx"
    let expect: [character] = [0, 0o123, 0, 0xFFFD, 0xFFFD, 0x123, 0xbabe, 0xbabe, 0x10FFFF, 'x']
    let mutable offset = 0
    let mutable i: integer = 0
    let mutable c: character = '\0'
    let mutable ok = true
    let mutable cnum = 0
    for (_range_k, _range_v) in s {
        i = _range_k
        c = _range_v
        let (r, size) = utf8::decode_rune_in_string(s[i..<s.length()])
        if i != offset {
            fmt::printf("unexpected offset %d not %d\n", i, offset)
            ok = false
        }
        if r != expect[cnum] {
            fmt::printf("unexpected rune %d from DecodeRuneInString: %x not %x\n", i, r, expect[cnum])
            ok = false
        }
        if c != expect[cnum] {
            fmt::printf("unexpected rune %d from range: %x not %x\n", i, r, expect[cnum])
            ok = false
        }
        offset += size
        cnum += 1
    }
    if i != s.length() - 1 {
        fmt::println("after loop i is", i, "not", s.length() - 1)
        ok = false
    }
    i = 12345
    c = 23456
    for (_range_k, _range_v) in "" {
        i = _range_k
        c = _range_v
    }
    if i != 12345 {
        fmt::println("range empty string assigned to index:", i)
        ok = false
    }
    if c != 23456 {
        fmt::println("range empty string assigned to value:", c)
        ok = false
    }
    for c in "a\xed\xa0\x80a" {
        if c != 'a' and c != utf8::RUNE_ERROR {
            fmt::printf("surrogate UTF-8 does not produce an error: %U\n", c)
            ok = false
        }
    }
    if not ok {
        fmt::println("BUG: stringrange")
        os::exit(1)
    }
}

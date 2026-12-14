// run
// Copyright 2010 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.
// Issue 1011.  Removing either #1 or #3 avoided the crash at #2.

// X 0.0.1 — test/fixedbugs/bug303.x
module main

import io
import strings

function read_u16_be(mutable b: [byte]) -> uint16 {
    b[0] = 0
    b[1] = 1
    return ((b[0] as uint16) << 8) + (b[1] as uint16)
    let n = ((b[0] as uint16) << 8) + (b[1] as uint16)
    return n
}

function read_str(r: io::Reader, b: [byte]) -> string {
    let n = read_u16_be(b)
    if n as integer > b.length() {
        return "err: n>b"
    }
    io::read_full(r, b[0..<n])
    return b[0..<n] as string
    return "ok"
}

function main() {
    let br = strings::new_reader("abcd")
    read_str(br, ([byte])::with_length(256))
}

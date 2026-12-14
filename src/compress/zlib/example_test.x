// Copyright 2012 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// Translated from go1.27.5 src/compress/zlib/example_test.go
module zlib_test

import bytes
import compress.zlib
import fmt
import io
import os

export function example_new_writer() {
    let mutable b = bytes::Buffer {}
    let mutable w = zlib::new_writer(&b)
    w.write("hello, world\n" as [byte])
    w.close()
    fmt::println(b.bytes())
}

export function example_new_reader() {
    let buff: [byte] = [
        120, 156, 0, 13, 0, 242, 255, 104, 101, 108, 108, 111, 44, 32, 119, 111, 114, 108, 100, 10,
        3, 0, 33, 231, 4, 147
    ]
    let b = bytes::new_reader(buff)
    let (r, err) = zlib::new_reader(b)
    if err != nil {
        panic(err)
    }
    io::copy(os::stdout, r)
    r.close()
}

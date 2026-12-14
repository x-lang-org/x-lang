// run
// Copyright 2022 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// X 0.0.1 — test/typeparam/issue376214.x
module main

function add<S: string | [byte]>(mutable buf: &[byte], s: S) {
    *buf = (*buf).extend(s)
}

function main() {
    let mutable buf: [byte] = nil
    add(&buf, "foo")
    add(&buf, "bar" as [byte])
    if buf as string != "foobar" {
        panic("got " + (buf as string))
    }
}

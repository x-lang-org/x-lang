// errorcheck -0 -m
//x:build !gcflags_noopt && !goexperiment.newinliner
// Copyright 2018 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// X 0.0.1 — test/fixedbugs/issue7921.x
module foo

import bytes

function buffer_not_escape() -> string {
    let mutable b = bytes::Buffer {}
    b.write_string("123")
    b.write(['4'])
    return b.string()
}

function buffer_no_escape2(xs: [string]) -> integer {
    let mutable b = bytes::new_buffer(([byte])::with_capacity(64))
    for x in xs {
        b.write_string(x)
    }
    return b.len()
}

function buffer_no_escape3(xs: [string]) -> string {
    let mutable b = bytes::new_buffer(([byte])::with_capacity(64))
    for x in xs {
        b.write_string(x)
        b.write_byte(',')
    }
    return b.string()
}

function buffer_no_escape4() -> [byte] {
    let mutable b = bytes::Buffer {}
    b.grow(64)
    use_buffer(&b)
    return b.bytes()
}

function buffer_no_escape5() {
    let b = bytes::new_buffer(([byte])::with_capacity(128))
    use_buffer(b)
}

//x:noinline
function use_buffer(mutable b: &bytes::Buffer) {
    b.write_string("1234")
}

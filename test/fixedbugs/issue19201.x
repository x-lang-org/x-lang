// run
// Copyright 2017 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// X 0.0.1 — test/fixedbugs/issue19201.x
module main

import encoding.binary

let ch1 = Channel<integer>::new()

let ch2 = Channel<integer>::new()

let bin = "a\000\000\001" as [byte]

let want = binary::big_endian.uint32(bin)

let c: Consumer = NoopConsumer {}

struct Msg {
    code: uint32,
}

interface Consumer {
    private function consume(_: Msg)
}

struct NoopConsumer {}

function (NoopConsumer).consume(_: Msg) {
}

function init() {
    ch1.close()
}

function main() {
    let mutable m = Msg {}
    m.code = binary::big_endian.uint32(bin)
    wait race {
        ch1.receive() => {
            c.consume(m)
            if m.code != want {
                panic("BigEndian read failed")
            }
        }
        ch2.receive() => {
        }
    }
}

// run
// Copyright 2021 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// X 0.0.1 — test/typeparam/issue47901.x
module main

export type Chan<T> = Channel<Chan<T>>

function (ch: Chan<T>).recv() -> Chan<T> {
    return ch.receive()
}

function main() {
    let ch = Channel<Chan<integer>>::new() as Chan<integer>
    concurrently { function() {
        ch.send(Chan<integer>::new())
    }() }
    ch.recv()
}

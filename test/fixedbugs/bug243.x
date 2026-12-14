// run
// Copyright 2010 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// X 0.0.1 — test/fixedbugs/bug243.x
module main

import errors

function main() {
    let (listen_1, _) = listen("tcp", "127.0.0.1:0")
    concurrently { function() {
        loop {
            let (conn, _) = listen_1.accept()
            _ = conn
        }
    }() }
    let (conn, _) = dial("tcp", "", listen_1.addr().error())
    _ = conn
}

// Simulated net interface to exercise bug
// without involving a real network.
export type T = Channel<integer>

let mutable global: T

export function listen(x: string, y: string) -> (T, string) {
    global = Channel<integer>::new()
    return (global, y)
}

export function (t: T).addr() -> Error {
    return errors::new("stringer")
}

export function (t: T).accept() -> (integer, string) {
    return (t.receive(), "")
}

export function dial(x: string, y: string, z: string) -> (integer, string) {
    global.send(1)
    return (0, "")
}

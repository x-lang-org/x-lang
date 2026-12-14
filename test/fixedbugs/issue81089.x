// run
// Copyright 2026 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// X 0.0.1 — test/fixedbugs/issue81089.x
module main

export interface Conn {
    function hello()
}

export struct Pool<T: Conn> {}

export function (p: &Pool<T>).hello(conn: T) {
    conn.hello()
}

export struct PoolConn {
    export conn: Conn,
}

export function (self_recv: PoolConn).hello() {
    self_recv.conn.hello()
}

export struct CustomConn {}

export function (p: CustomConn).hello() {
    called = true
}

export function new_pool<T: Conn>() -> &Pool<T> {
    return &Pool<T> {}
}

let mutable called: boolean

function main() {
    new_pool<&PoolConn>().hello(&PoolConn { conn: CustomConn {} })
    if not called {
        panic("the embedded interface method Hello was not called")
    }
}

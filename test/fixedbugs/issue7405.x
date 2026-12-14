// compile
// Copyright 2014 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.
// Issue 7405: the equality function for struct with many
// embedded fields became more complex after fixing issue 7366,
// leading to out of registers on 386.

// X 0.0.1 — test/fixedbugs/issue7405.x
module p

export struct T1 {
    export t2: T2,
    export t3: T3,
    export t4: T4,
}

export function (self_recv: T1).a() {
    self_recv.t2.conn.a()
}

export struct T2 {
    export conn: Conn,
}

export function (self_recv: T2).a() {
    self_recv.conn.a()
}

export struct T3 {
    export packet_conn: PacketConn,
}

export function (self_recv: T3).b() {
    self_recv.packet_conn.b()
}

export struct T4 {
    export packet_conn: PacketConn,
    export t5: T5,
}

export function (self_recv: T4).b() {
    self_recv.packet_conn.b()
}

export struct T5 {
    x: integer,
    export t6: T6,
}

export struct T6 {
    y: integer,
    z: integer,
}

export interface Conn {
    function a()
}

export interface PacketConn {
    function b()
}

export function f(a: T1, b: T1) -> boolean {
    return a == b
}

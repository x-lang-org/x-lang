// run
// Copyright 2016 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// X 0.0.1 — test/fixedbugs/issue15528.x
module main

import fmt
import io
import os
import reflect
import unsafe

export struct RWS {}

export function (x: &RWS).read(p: [byte]) -> (integer, Error) {
    let n: integer = 0
    let err: Error = nil
    return (n, err)
}

export function (x: &RWS).write(p: [byte]) -> (integer, Error) {
    let n: integer = 0
    let err: Error = nil
    return (n, err)
}

export function (x: &RWS).seek(offset: int64, whence: integer) -> (int64, Error) {
    let n: int64 = 0
    let err: Error = nil
    return (n, err)
}

export function (x: &RWS).string() -> string {
    return "rws"
}

function make_rws() -> io::ReadWriteSeeker {
    return &RWS {}
}

function make_stringer() -> fmt::Stringer {
    return &RWS {}
}

// Test correct construction of static empty interface values
let efaces = ([struct { x: any, s: string }; 16]) { struct { x: any, s: string } { x: nil, s: "<nil> <nil>" }, struct { x: any, s: string } { x: 1, s: "int 1" }, struct { x: any, s: string } { x: 1 as integer, s: "int 1" }, struct { x: any, s: string } { x: 2 as integer as Int, s: "main.Int Int=2" }, struct { x: any, s: string } { x: 3 as Int as integer, s: "int 3" }, struct { x: any, s: string } { x: ([integer; 1]) { 2 }, s: "[1]int [2]" }, struct { x: any, s: string } { x: nil as io::ReadWriteSeeker as io::ReadWriter as io::Reader, s: "<nil> <nil>" }, struct { x: any, s: string } { x: (&RWS {}) as io::ReadWriteSeeker as io::ReadWriter as io::Reader, s: "*main.RWS rws" }, struct { x: any, s: string } { x: make_rws(), s: "*main.RWS rws" }, struct { x: any, s: string } { x: { "here": "there" }, s: "map[string]string map[here:there]" }, struct { x: any, s: string } { x: nil as Channel<boolean>, s: "chan bool <nil>" }, struct { x: any, s: string } { x: 0 as uintptr as unsafe::Pointer, s: "unsafe.Pointer <nil>" }, struct { x: any, s: string } { x: nil as &byte, s: "*uint8 <nil>" }, struct { x: any, s: string } { x: nil as &os::File as io::Writer, s: "*os.File <nil>" }, struct { x: any, s: string } { x: nil as &os::File as io::Writer as any, s: "*os.File <nil>" }, struct { x: any, s: string } { x: nil as &Int as Strunger as fmt::Stringer, s: "*main.Int <nil>" } }

export type Int = integer

export function (i: Int).string() -> string {
    return fmt::sprintf("Int=%d", i)
}

export function (i: Int).strung() {
}

export interface Strunger extends fmt::Stringer {
    function strung()
}

// Test correct construction of static non-empty interface values
let ifaces = ([struct { x: fmt::Stringer, s: string }; 7]) { struct { x: fmt::Stringer, s: string } { x: nil, s: "<nil> <nil> %!s(<nil>)" }, struct { x: fmt::Stringer, s: string } { x: 3 as Int, s: "main.Int 3 Int=3" }, struct { x: fmt::Stringer, s: string } { x: 4 as Int as integer as Int, s: "main.Int 4 Int=4" }, struct { x: fmt::Stringer, s: string } { x: 5 as Int as Strunger, s: "main.Int 5 Int=5" }, struct { x: fmt::Stringer, s: string } { x: make_stringer(), s: "*main.RWS &main.RWS{} rws" }, struct { x: fmt::Stringer, s: string } { x: nil as fmt::Stringer, s: "<nil> <nil> %!s(<nil>)" }, struct { x: fmt::Stringer, s: string } { x: nil as &RWS, s: "*main.RWS (*main.RWS)(nil) rws" } }

let one: integer = 1

let iptr: any = &one

let mutable clos: integer

let f: any = function() {
    clos += 1
}

let deep: any = ([struct { a: &[byte; 2] }; 1]) { struct { a: &[byte; 2] } { a: &([byte; 2]) { 'z', 'w' } } }

let ch: any = Channel<boolean>::new(1)

function main() {
    let mutable fail: boolean = false
    for (i, test) in efaces {
        let s = fmt::sprintf("%[1]T %[1]v", test.x)
        if s != test.s {
            fmt::printf("eface(%d)=%q want %q\n", i, s, test.s)
            fail = true
        }
    }
    for (i, test) in ifaces {
        let s = fmt::sprintf("%[1]T %#[1]v %[1]s", test.x)
        if s != test.s {
            fmt::printf("iface(%d)=%q want %q\n", i, s, test.s)
            fail = true
        }
    }
    {
        let got = *assert_as<&integer>(iptr)
        if got != 1 {
            fmt::printf("bad int ptr %d\n", got)
            fail = true
        }
    }
    (assert_as<() -> unit>(f))()
    (assert_as<() -> unit>(f))()
    (assert_as<() -> unit>(f))()
    if clos != 3 {
        fmt::printf("bad closure exec %d\n", clos)
        fail = true
    }
    if not reflect::deep_equal(*assert_as<[struct { a: &[byte; 2] }; 1]>(deep)[0].a, ([byte; 2]) { 'z', 'w' }) {
        fmt::printf("bad deep directiface\n")
        fail = true
    }
    let cc = assert_as<Channel<boolean>>(ch)
    cc.send(true)
    {
        let got = cc.receive()
        if not got {
            fmt::printf("bad chan\n")
            fail = true
        }
    }
    if fail {
        fmt::println("BUG")
        os::exit(1)
    }
}

// run
// Copyright 2009 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.
// Test close(c), receive of closed channel.
//
// TODO(rsc): Doesn't check behavior of close(c) when there
// are blocked senders/receivers.

// X 0.0.1 — test/closedchan.x
module main

import os

let mutable failed: boolean

export interface Chan {
    function send(_: integer)
    function nbsend(_: integer) -> boolean
    function recv() -> integer
    function nbrecv() -> (integer, boolean)
    function recv2() -> (integer, boolean)
    function nbrecv2() -> (integer, boolean, boolean)
    function close()
    function impl() -> string
}

// direct channel operations when possible
export type XChan = Channel<integer>

export function (c: XChan).send(x: integer) {
    c.send(x)
}

export function (c: XChan).nbsend(x: integer) -> boolean {
    wait race {
        c.send(x) => {
            return true
        }
        _ => {
            return false
        }
    }
    panic("nbsend")
}

export function (c: XChan).recv() -> integer {
    return c.receive()
}

export function (c: XChan).nbrecv() -> (integer, boolean) {
    wait race {
        let x = c.receive() => {
            return (x, true)
        }
        _ => {
            return (0, false)
        }
    }
    panic("nbrecv")
}

export function (c: XChan).recv2() -> (integer, boolean) {
    let (x, ok) = c.receive()
    return (x, ok)
}

export function (c: XChan).nbrecv2() -> (integer, boolean, boolean) {
    wait race {
        let (x, ok) = c.receive() => {
            return (x, ok, true)
        }
        _ => {
            return (0, false, false)
        }
    }
    panic("nbrecv2")
}

export function (c: XChan).close() {
    c.close()
}

export function (c: XChan).impl() -> string {
    return "(<- operator)"
}

// indirect operations via select
export type SChan = Channel<integer>

export function (c: SChan).send(x: integer) {
    wait race {
        c.send(x) => {
        }
    }
}

export function (c: SChan).nbsend(x: integer) -> boolean {
    wait race {
        _ => {
            return false
        }
        c.send(x) => {
            return true
        }
    }
    panic("nbsend")
}

export function (c: SChan).recv() -> integer {
    wait race {
        let x = c.receive() => {
            return x
        }
    }
    panic("recv")
}

export function (c: SChan).nbrecv() -> (integer, boolean) {
    wait race {
        _ => {
            return (0, false)
        }
        let x = c.receive() => {
            return (x, true)
        }
    }
    panic("nbrecv")
}

export function (c: SChan).recv2() -> (integer, boolean) {
    wait race {
        let (x, ok) = c.receive() => {
            return (x, ok)
        }
    }
    panic("recv")
}

export function (c: SChan).nbrecv2() -> (integer, boolean, boolean) {
    wait race {
        _ => {
            return (0, false, false)
        }
        let (x, ok) = c.receive() => {
            return (x, ok, true)
        }
    }
    panic("nbrecv")
}

export function (c: SChan).close() {
    c.close()
}

export function (c: SChan).impl() -> string {
    return "(select)"
}

// indirect operations via larger selects
let dummy = Channel<boolean>::new()

export type SSChan = Channel<integer>

export function (c: SSChan).send(x: integer) {
    wait race {
        c.send(x) => {
        }
        dummy.receive() => {
        }
    }
}

export function (c: SSChan).nbsend(x: integer) -> boolean {
    wait race {
        _ => {
            return false
        }
        dummy.receive() => {
        }
        c.send(x) => {
            return true
        }
    }
    panic("nbsend")
}

export function (c: SSChan).recv() -> integer {
    wait race {
        dummy.receive() => {
        }
        let x = c.receive() => {
            return x
        }
    }
    panic("recv")
}

export function (c: SSChan).nbrecv() -> (integer, boolean) {
    wait race {
        dummy.receive() => {
        }
        _ => {
            return (0, false)
        }
        let x = c.receive() => {
            return (x, true)
        }
    }
    panic("nbrecv")
}

export function (c: SSChan).recv2() -> (integer, boolean) {
    wait race {
        dummy.receive() => {
        }
        let (x, ok) = c.receive() => {
            return (x, ok)
        }
    }
    panic("recv")
}

export function (c: SSChan).nbrecv2() -> (integer, boolean, boolean) {
    wait race {
        dummy.receive() => {
        }
        _ => {
            return (0, false, false)
        }
        let (x, ok) = c.receive() => {
            return (x, ok, true)
        }
    }
    panic("nbrecv")
}

export function (c: SSChan).close() {
    c.close()
}

export function (c: SSChan).impl() -> string {
    return "(select)"
}

function should_panic(f: () -> unit) {
    defer function() {
        if recover() == nil {
            panic("did not panic")
        }
    }()
    f()
}

function test1(c: Chan) {
    {
        let mutable i = 0
        while i < 3 {
            {
                let x = c.recv()
                if x != 0 {
                    println("test1: recv on closed:", x, c.impl())
                    failed = true
                }
            }
            {
                let (x, ok) = c.recv2()
                if x != 0 or ok {
                    println("test1: recv2 on closed:", x, ok, c.impl())
                    failed = true
                }
            }
            let (mutable x, mutable selected) = c.nbrecv()
            if x != 0 or not selected {
                println("test1: recv on closed nb:", x, selected, c.impl())
                failed = true
            }
            let mutable ok: boolean = false
            (x, ok, selected) = c.nbrecv2()
            if x != 0 or ok or not selected {
                println("test1: recv2 on closed nb:", x, ok, selected, c.impl())
                failed = true
            }
            i += 1
        }
    }
    should_panic(function() {
        c.nbsend(1)
    })
    {
        let x = c.recv()
        if x != 0 {
            println("test1: recv on closed got non-zero after send on closed:", x, c.impl())
            failed = true
        }
    }
    should_panic(function() {
        c.send(2)
    })
    {
        let x = c.recv()
        if x != 0 {
            println("test1: recv on closed got non-zero after send on closed:", x, c.impl())
            failed = true
        }
    }
}

function testasync1(c: Chan) {
    {
        let x = c.recv()
        if x != 1 {
            println("testasync1: Recv did not get 1:", x, c.impl())
            failed = true
        }
    }
    test1(c)
}

function testasync2(c: Chan) {
    {
        let (x, ok) = c.recv2()
        if x != 1 or not ok {
            println("testasync1: Recv did not get 1, true:", x, ok, c.impl())
            failed = true
        }
    }
    test1(c)
}

function testasync3(c: Chan) {
    {
        let (x, selected) = c.nbrecv()
        if x != 1 or not selected {
            println("testasync2: Nbrecv did not get 1, true:", x, selected, c.impl())
            failed = true
        }
    }
    test1(c)
}

function testasync4(c: Chan) {
    {
        let (x, ok, selected) = c.nbrecv2()
        if x != 1 or not ok or not selected {
            println("testasync2: Nbrecv did not get 1, true, true:", x, ok, selected, c.impl())
            failed = true
        }
    }
    test1(c)
}

function closedsync() -> Channel<integer> {
    let c = Channel<integer>::new()
    c.close()
    return c
}

function closedasync() -> Channel<integer> {
    let c = Channel<integer>::new(2)
    c.send(1)
    c.close()
    return c
}

let mks: [(Channel<integer>) -> Chan] = [function(c: Channel<integer>) -> Chan {
    return c as XChan
}, function(c: Channel<integer>) -> Chan {
    return c as SChan
}, function(c: Channel<integer>) -> Chan {
    return c as SSChan
}]

let testcloseds: [(Chan) -> unit] = [testasync1, testasync2, testasync3, testasync4]

function main() {
    for mk in mks {
        test1(mk(closedsync()))
    }
    for testclosed in testcloseds {
        for mk in mks {
            testclosed(mk(closedasync()))
        }
    }
    let mutable ch: Channel<integer> = nil
    should_panic(function() {
        ch.close()
    })
    ch = Channel<integer>::new()
    ch.close()
    should_panic(function() {
        ch.close()
    })
    if failed {
        os::exit(1)
    }
}

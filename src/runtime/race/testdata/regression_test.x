// Copyright 2012 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// Code patterns that caused problems in the past.

module race_test

import testing

export struct LogImpl {
    x: integer,
}

export function new_log() -> LogImpl {
    let mutable l: LogImpl = LogImpl {}
    let mutable c = Channel<boolean>::new()
    concurrently { function() {
            _ = l
            c.send(true)
        }() }
    l = LogImpl {}
    c.receive()
    return l
}

let mutable _: LogImpl = new_log()

export function make_map() -> {integer: integer} {
    return ({integer: integer})::new()
}

export function instrument_map_len() {
    _ = make_map().length()
}

export function instrument_map_len2() {
    let mutable m = ({integer: {integer: integer}})::new()
    _ = m[0].length()
}

export function instrument_map_len3() {
    let mutable m = ({integer: &{integer: integer}})::new()
    _ = (*m[0]).length()
}

export function test_race_unaddressable_map_len(mutable t: &testing::T) {
    let mutable m = ({integer: {integer: integer}})::new()
    let mutable ch = Channel<integer>::new(1)
    m[0] = ({integer: integer})::new()
    concurrently { function() {
            _ = m[0].length()
            ch.send(0)
        }() }
    m[0][0] = 1
    ch.receive()
}

export struct Rect {
    x: integer,
    y: integer,
}

export struct Image {
    min: Rect,
    max: Rect,
}

//x:noinline
export function new_image() -> Image {
    return Image {}
}

export function addr_of_temp() {
    _ = new_image().min
}

export type TypeID = integer

function (mutable t: &TypeID).encode_type(mutable x: integer) -> (TypeID, Error) {
    when x is {
        0 => {
            return t.encode_type(x * x)
        }
    }
    return (0, nil)
}

type Stack = [integer]

function (mutable s: &Stack).push(mutable x: integer) {
    *s = (*s).appending(x)
}

function (mutable s: &Stack).pop() -> integer {
    let mutable i = (*s).length()
    let mutable n = (*s)[i - 1]
    *s = (*s)[..<i - 1]
    return n
}

export function test_no_race_stack_push_pop(mutable t: &testing::T) {
    let mutable s: Stack = nil
    concurrently { function(mutable s_1: &Stack) {
        }(&s) }
    s.push(1)
    let mutable x = s.pop()
    _ = x
}

export struct RpcChan {
    c: Channel<boolean>,
}

let mutable make_chan_calls: integer

//x:noinline
function make_chan() -> &RpcChan {
    make_chan_calls += 1
    let mutable c = &RpcChan { c: Channel<boolean>::new(1) }
    c.c.send(true)
    return c
}

function call() -> boolean {
    let mutable x = make_chan().c.receive()
    return x
}

export function test_no_race_rpc_chan(mutable t: &testing::T) {
    make_chan_calls = 0
    _ = call()
    if make_chan_calls != 1 {
        t.fatalf("makeChanCalls %d, expected 1\n", make_chan_calls)
    }
}

function div_in_slice() {
    let mutable v = ([int64])::with_length(10)
    let mutable i = 1
    _ = v[(i * 4) / 3]
}

export function test_no_race_return(mutable t: &testing::T) {
    let mutable c = Channel<integer>::new()
    no_race_return(c)
    c.receive()
}

// Return used to do an implicit a = a, causing a read/write race
// with the goroutine. Compiler has an optimization to avoid that now.
// See issue 4014.
function no_race_return(mutable c: Channel<integer>) -> (integer, integer) {
    let mutable a: integer = 0
    a = 42
    concurrently { function() {
            _ = a
            c.send(1)
        }() }
    return (a, 10)
}

function issue5431() {
    let mutable p: &&Inltype = nil
    if inlinetest(p).x and inlinetest(p).y {
    } else if inlinetest(p).x or inlinetest(p).y {
    }
}

struct Inltype {
    x: boolean,
    y: boolean,
}

function inlinetest(mutable p: &&Inltype) -> &Inltype {
    return *p
}

interface Iface {
    function foo() -> &struct { b: boolean }
}

export type Int = integer

export function (mutable i: Int).foo() -> &struct { b: boolean } {
    return &struct { b: boolean } { b: false }
}

export function test_no_race_for_infinite_loop(mutable t: &testing::T) {
    let mutable x: Int = 0
    while (x as Iface).foo().b {
    }
}

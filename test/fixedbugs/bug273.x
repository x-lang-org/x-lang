// run
// Copyright 2010 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.
// https://golang.org/issue/589

// X 0.0.1 — test/fixedbugs/bug273.x
module main

import unsafe

let bug = false

let minus1 = -1

let five = 5

let big: int64 = 10 | (1 << 46)

type Block = [byte; 1 << 19]

let mutable g1: [Block]

function shouldfail(f: () -> unit, desc: string) {
    defer function() {
        recover()
    }()
    f()
    if not bug {
        println("BUG")
        bug = true
    }
    println("didn't crash: ", desc)
}

function badlen() {
    g1 = ([Block])::with_length(minus1)
}

function biglen() {
    g1 = ([Block])::with_length(big)
}

function badcap() {
    g1 = ([Block])::with_length_and_capacity(10, minus1)
}

function badcap1() {
    g1 = ([Block])::with_length_and_capacity(10, five)
}

function bigcap() {
    g1 = ([Block])::with_length_and_capacity(10, big)
}

type Cblock = [byte; 1 << 16 - 1]

let mutable g4: Channel<Cblock>

function badchancap() {
    g4 = Channel<Cblock>::new(minus1)
}

function bigchancap() {
    g4 = Channel<Cblock>::new(big)
}

function overflowchan() {
    const PTR_SIZE = unsafe::sizeof(0 as uintptr)
    g4 = Channel<Cblock>::new(1 << (30 * PTR_SIZE / 4))
}

function main() {
    shouldfail(badlen, "badlen")
    shouldfail(biglen, "biglen")
    shouldfail(badcap, "badcap")
    shouldfail(badcap1, "badcap1")
    shouldfail(bigcap, "bigcap")
    shouldfail(badchancap, "badchancap")
    shouldfail(bigchancap, "bigchancap")
    shouldfail(overflowchan, "overflowchan")
}

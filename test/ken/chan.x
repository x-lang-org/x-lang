// run
// Copyright 2009 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.
// Test communication operations including select.

// X 0.0.1 — test/ken/chan.x
module main

import os
import runtime
import sync

let mutable randx: integer

function nrand(n: integer) -> integer {
    randx += 10007
    if randx >= 1000000 {
        randx -= 1000000
    }
    return randx % n
}

export struct Chan {
    sc: Channel<integer>,
    rc: Channel<integer>,
    sv: integer,
    rv: integer,
}

let mutable nproc: integer

let mutable nproc_lock: sync::Mutex

let mutable cval: integer

let end: integer = 10000

let mutable totr: integer

let mutable tots: integer

let mutable tot_lock: sync::Mutex

let mutable nc: &Chan

function init() {
    nc = &Chan {}
}

function change_nproc(adjust: integer) -> integer {
    nproc_lock.lock()
    nproc += adjust
    let ret = nproc
    nproc_lock.unlock()
    return ret
}

function mkchan(c: integer, n: integer) -> [&Chan] {
    let mutable ca = ([&Chan])::with_length(n)
    {
        let mutable i = 0
        while i < n {
            cval = cval + 100
            let mutable ch = &Chan {}
            ch.sc = Channel<integer>::new(c)
            ch.rc = ch.sc
            ch.sv = cval
            ch.rv = cval
            ca[i] = ch
            i += 1
        }
    }
    return ca
}

function expect(v: integer, v0: integer) -> integer {
    if v == v0 {
        if v % 100 == 75 {
            return end
        }
        return v + 1
    }
    print("got ", v, " expected ", v0 + 1, "\n")
    panic("fail")
}

function (mutable c: &Chan).send() -> boolean {
    tot_lock.lock()
    tots += 1
    tot_lock.unlock()
    c.sv = expect(c.sv, c.sv)
    if c.sv == end {
        c.sc = nil
        return true
    }
    return false
}

function send(mutable c: &Chan) {
    loop {
        {
            let mutable r = nrand(10)
            while r >= 0 {
                runtime::gosched()
                r -= 1
            }
        }
        c.sc.send(c.sv)
        if c.send() {
            break
        }
    }
    change_nproc(-1)
}

function (mutable c: &Chan).recv(v: integer) -> boolean {
    tot_lock.lock()
    totr += 1
    tot_lock.unlock()
    c.rv = expect(c.rv, v)
    if c.rv == end {
        c.rc = nil
        return true
    }
    return false
}

function recv(mutable c: &Chan) {
    let mutable v: integer = 0
    loop {
        {
            let mutable r = nrand(10)
            while r >= 0 {
                runtime::gosched()
                r -= 1
            }
        }
        v = c.rc.receive()
        if c.recv(v) {
            break
        }
    }
    change_nproc(-1)
}

function sel(mutable r0: &Chan, mutable r1: &Chan, mutable r2: &Chan, mutable r3: &Chan, mutable s0: &Chan, mutable s1: &Chan, mutable s2: &Chan, mutable s3: &Chan) {
    let mutable v: integer = 0
    let mutable a = 0
    if r0.rc != nil {
        a += 1
    }
    if r1.rc != nil {
        a += 1
    }
    if r2.rc != nil {
        a += 1
    }
    if r3.rc != nil {
        a += 1
    }
    if s0.sc != nil {
        a += 1
    }
    if s1.sc != nil {
        a += 1
    }
    if s2.sc != nil {
        a += 1
    }
    if s3.sc != nil {
        a += 1
    }
    loop {
        {
            let mutable r = nrand(5)
            while r >= 0 {
                runtime::gosched()
                r -= 1
            }
        }
        wait race {
            v = r0.rc.receive() => {
                if r0.recv(v) {
                    a -= 1
                }
            }
            v = r1.rc.receive() => {
                if r1.recv(v) {
                    a -= 1
                }
            }
            v = r2.rc.receive() => {
                if r2.recv(v) {
                    a -= 1
                }
            }
            v = r3.rc.receive() => {
                if r3.recv(v) {
                    a -= 1
                }
            }
            s0.sc.send(s0.sv) => {
                if s0.send() {
                    a -= 1
                }
            }
            s1.sc.send(s1.sv) => {
                if s1.send() {
                    a -= 1
                }
            }
            s2.sc.send(s2.sv) => {
                if s2.send() {
                    a -= 1
                }
            }
            s3.sc.send(s3.sv) => {
                if s3.send() {
                    a -= 1
                }
            }
        }
        if a == 0 {
            break
        }
    }
    change_nproc(-1)
}

// direct send to direct recv
function test1(c: &Chan) {
    change_nproc(2)
    concurrently { send(c) }
    concurrently { recv(c) }
}

// direct send to select recv
function test2(c: integer) {
    let ca = mkchan(c, 4)
    change_nproc(4)
    concurrently { send(ca[0]) }
    concurrently { send(ca[1]) }
    concurrently { send(ca[2]) }
    concurrently { send(ca[3]) }
    change_nproc(1)
    concurrently { sel(ca[0], ca[1], ca[2], ca[3], nc, nc, nc, nc) }
}

// select send to direct recv
function test3(c: integer) {
    let ca = mkchan(c, 4)
    change_nproc(4)
    concurrently { recv(ca[0]) }
    concurrently { recv(ca[1]) }
    concurrently { recv(ca[2]) }
    concurrently { recv(ca[3]) }
    change_nproc(1)
    concurrently { sel(nc, nc, nc, nc, ca[0], ca[1], ca[2], ca[3]) }
}

// select send to select recv
function test4(c: integer) {
    let ca = mkchan(c, 4)
    change_nproc(2)
    concurrently { sel(nc, nc, nc, nc, ca[0], ca[1], ca[2], ca[3]) }
    concurrently { sel(ca[0], ca[1], ca[2], ca[3], nc, nc, nc, nc) }
}

function test5(c: integer) {
    let ca = mkchan(c, 8)
    change_nproc(2)
    concurrently { sel(ca[4], ca[5], ca[6], ca[7], ca[0], ca[1], ca[2], ca[3]) }
    concurrently { sel(ca[0], ca[1], ca[2], ca[3], ca[4], ca[5], ca[6], ca[7]) }
}

function test6(c: integer) {
    let ca = mkchan(c, 12)
    change_nproc(4)
    concurrently { send(ca[4]) }
    concurrently { send(ca[5]) }
    concurrently { send(ca[6]) }
    concurrently { send(ca[7]) }
    change_nproc(4)
    concurrently { recv(ca[8]) }
    concurrently { recv(ca[9]) }
    concurrently { recv(ca[10]) }
    concurrently { recv(ca[11]) }
    change_nproc(2)
    concurrently { sel(ca[4], ca[5], ca[6], ca[7], ca[0], ca[1], ca[2], ca[3]) }
    concurrently { sel(ca[0], ca[1], ca[2], ca[3], ca[8], ca[9], ca[10], ca[11]) }
}

// wait for outstanding tests to finish
function wait() {
    runtime::gosched()
    while change_nproc(0) != 0 {
        runtime::gosched()
    }
}

// run all tests with specified buffer size
function tests(c: integer) {
    let ca = mkchan(c, 4)
    test1(ca[0])
    test1(ca[1])
    test1(ca[2])
    test1(ca[3])
    wait()
    test2(c)
    wait()
    test3(c)
    wait()
    test4(c)
    wait()
    test5(c)
    wait()
    test6(c)
    wait()
}

// run all test with 4 buffser sizes
function main() {
    tests(0)
    tests(1)
    tests(10)
    tests(100)
    let t = 4 * (4 * 4 + 8 + 12) * 76
    if tots != t or totr != t {
        print("tots=", tots, " totr=", totr, " sb=", t, "\n")
        os::exit(1)
    }
    os::exit(0)
}

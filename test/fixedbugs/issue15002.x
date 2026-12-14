// run
//x:build amd64 && (linux || darwin)
// Copyright 2016 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// X 0.0.1 — test/fixedbugs/issue15002.x
module main

import fmt
import syscall

// Use global variables so the compiler
// doesn't know that they are constants.
let p = syscall::getpagesize()

let zero = 0

let one = 1

function main() {
    let (b, mutable err) = syscall::mmap(-1, 0, 2 * p, syscall::PROT_READ | syscall::PROT_WRITE, syscall::MAP_ANON | syscall::MAP_PRIVATE)
    if err != nil {
        panic(err)
    }
    err = syscall::mprotect(b[p..], syscall::PROT_NONE)
    if err != nil {
        panic(err)
    }
    let x = b[p - one..<p]
    test16(x)
    test16i(x, 0)
    test32(x)
    test32i(x, 0)
    test64(x)
    test64i(x, 0)
}

function test16(x: [byte]) -> uint16 {
    defer function() {
        let r = recover()
        if r == nil {
            panic("no fault or bounds check failure happened")
        }
        let s = fmt::sprintf("%s", r)
        if s != "runtime error: index out of range [1] with length 1" {
            panic("bad panic: " + s)
        }
    }()
    return (x[0] as uint16) | ((x[1] as uint16) << 8)
}

function test16i(x: [byte], i: integer) -> uint16 {
    defer function() {
        let r = recover()
        if r == nil {
            panic("no fault or bounds check failure happened")
        }
        let s = fmt::sprintf("%s", r)
        if s != "runtime error: index out of range [1] with length 1" {
            panic("bad panic: " + s)
        }
    }()
    return (x[i] as uint16) | ((x[i + 1] as uint16) << 8)
}

function test32(x: [byte]) -> uint32 {
    defer function() {
        let r = recover()
        if r == nil {
            panic("no fault or bounds check failure happened")
        }
        let s = fmt::sprintf("%s", r)
        if s != "runtime error: index out of range [1] with length 1" {
            panic("bad panic: " + s)
        }
    }()
    return (x[0] as uint32) | ((x[1] as uint32) << 8) | ((x[2] as uint32) << 16) | ((x[3] as uint32) << 24)
}

function test32i(x: [byte], i: integer) -> uint32 {
    defer function() {
        let r = recover()
        if r == nil {
            panic("no fault or bounds check failure happened")
        }
        let s = fmt::sprintf("%s", r)
        if s != "runtime error: index out of range [1] with length 1" {
            panic("bad panic: " + s)
        }
    }()
    return (x[i] as uint32) | ((x[i + 1] as uint32) << 8) | ((x[i + 2] as uint32) << 16) | ((x[i + 3] as uint32) << 24)
}

function test64(x: [byte]) -> uint64 {
    defer function() {
        let r = recover()
        if r == nil {
            panic("no fault or bounds check failure happened")
        }
        let s = fmt::sprintf("%s", r)
        if s != "runtime error: index out of range [1] with length 1" {
            panic("bad panic: " + s)
        }
    }()
    return (x[0] as uint64) | ((x[1] as uint64) << 8) | ((x[2] as uint64) << 16) | ((x[3] as uint64) << 24) | ((x[4] as uint64) << 32) | ((x[5] as uint64) << 40) | ((x[6] as uint64) << 48) | ((x[7] as uint64) << 56)
}

function test64i(x: [byte], i: integer) -> uint64 {
    defer function() {
        let r = recover()
        if r == nil {
            panic("no fault or bounds check failure happened")
        }
        let s = fmt::sprintf("%s", r)
        if s != "runtime error: index out of range [1] with length 1" {
            panic("bad panic: " + s)
        }
    }()
    return (x[i + 0] as uint64) | ((x[i + 1] as uint64) << 8) | ((x[i + 2] as uint64) << 16) | ((x[i + 3] as uint64) << 24) | ((x[i + 4] as uint64) << 32) | ((x[i + 5] as uint64) << 40) | ((x[i + 6] as uint64) << 48) | ((x[i + 7] as uint64) << 56)
}

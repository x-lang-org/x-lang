// run
// Copyright 2009 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.
// Test the cap predeclared function applied to channels.

// X 0.0.1 — test/chancap.x
module main

import strings
import unsafe

export type T = Channel<integer>

const PTR_SIZE = unsafe::sizeof(nil as &byte)

function main() {
    let mutable c = T::new(10)
    if c.length() != 0 or c.capacity() != 10 {
        println("chan len/cap ", c.length(), c.capacity(), " want 0 10")
        panic("fail")
    }
    {
        let mutable i = 0
        while i < 3 {
            c.send(i)
            i += 1
        }
    }
    if c.length() != 3 or c.capacity() != 10 {
        println("chan len/cap ", c.length(), c.capacity(), " want 3 10")
        panic("fail")
    }
    c = T::new()
    if c.length() != 0 or c.capacity() != 0 {
        println("chan len/cap ", c.length(), c.capacity(), " want 0 0")
        panic("fail")
    }
    let mutable n = -1
    should_panic("makechan: size out of range", function() {
        _ = T::new(n)
    })
    should_panic("makechan: size out of range", function() {
        _ = T::new(n as int64)
    })
    if PTR_SIZE == 8 {
        let mutable n2: int64 = 1 << 59
        should_panic("makechan: size out of range", function() {
            _ = T::new(n2 as integer)
        })
        n2 = (1 << 63) - 1
        should_panic("makechan: size out of range", function() {
            _ = T::new(n2 as integer)
        })
    } else {
        n = (1 << 31) - 1
        should_panic("makechan: size out of range", function() {
            _ = T::new(n)
        })
        should_panic("makechan: size out of range", function() {
            _ = T::new(n as int64)
        })
    }
}

function should_panic(str: string, f: () -> unit) {
    defer function() {
        let err = recover()
        if err == nil {
            panic("did not panic")
        }
        let s = (assert_as<Error>(err)).error()
        if not strings::contains(s, str) {
            panic("got panic " + s + ", want " + str)
        }
    }()
    f()
}

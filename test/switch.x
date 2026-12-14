// run
// Copyright 2009 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.
// Test switch statements.

// X 0.0.1 — test/switch.x
module main

import os

function assert(cond: boolean, msg: string) {
    if not cond {
        print("assertion fail: ", msg, "\n")
        panic(1)
    }
}

function main() {
    let i5 = 5
    let i7 = 7
    let hello = "hello"
    when {
        i5 < 5 => {
            assert(false, "<")
        }
        i5 == 5 => {
            assert(true, "!")
        }
        i5 > 5 => {
            assert(false, ">")
        }
    }
    when {
        i5 < 5 => {
            assert(false, "<")
        }
        i5 == 5 => {
            assert(true, "!")
        }
        i5 > 5 => {
            assert(false, ">")
        }
    }
    {
        let x = 5
        when {
            i5 < x => {
                assert(false, "<")
            }
            i5 == x => {
                assert(true, "!")
            }
            i5 > x => {
                assert(false, ">")
            }
        }
    }
    {
        let x = 5
        when {
            i5 < x => {
                assert(false, "<")
            }
            i5 == x => {
                assert(true, "!")
            }
            i5 > x => {
                assert(false, ">")
            }
        }
    }
    when i5 is {
        0 => {
            assert(false, "0")
        }
        1 => {
            assert(false, "1")
        }
        2 => {
            assert(false, "2")
        }
        3 => {
            assert(false, "3")
        }
        4 => {
            assert(false, "4")
        }
        5 => {
            assert(true, "5")
        }
        6 => {
            assert(false, "6")
        }
        7 => {
            assert(false, "7")
        }
        8 => {
            assert(false, "8")
        }
        9 => {
            assert(false, "9")
        }
        _ => {
            assert(false, "default")
        }
    }
    when i5 is {
        0 | 1 | 2 | 3 | 4 => {
            assert(false, "4")
        }
        5 => {
            assert(true, "5")
        }
        6 | 7 | 8 | 9 => {
            assert(false, "9")
        }
        _ => {
            assert(false, "default")
        }
    }
    when i5 is {
        0 => {
        }
        1 => {
        }
        2 => {
        }
        3 => {
        }
        4 => {
            assert(false, "4")
        }
        5 => {
            assert(true, "5")
        }
        6 => {
        }
        7 => {
        }
        8 => {
        }
        9 => {
        }
        _ => {
            assert(i5 == 5, "good")
        }
    }
    when i5 is {
        0 => {
            let dummy = 0
            _ = dummy
            {
                let dummy = 0
                _ = dummy
            }
            {
                let dummy = 0
                _ = dummy
            }
            {
                let dummy = 0
                _ = dummy
            }
            {
                let dummy = 0
                _ = dummy
                assert(false, "4")
            }
        }
        1 => {
            let dummy = 0
            _ = dummy
            {
                let dummy = 0
                _ = dummy
            }
            {
                let dummy = 0
                _ = dummy
            }
            {
                let dummy = 0
                _ = dummy
                assert(false, "4")
            }
        }
        2 => {
            let dummy = 0
            _ = dummy
            {
                let dummy = 0
                _ = dummy
            }
            {
                let dummy = 0
                _ = dummy
                assert(false, "4")
            }
        }
        3 => {
            let dummy = 0
            _ = dummy
            {
                let dummy = 0
                _ = dummy
                assert(false, "4")
            }
        }
        4 => {
            let dummy = 0
            _ = dummy
            assert(false, "4")
        }
        5 => {
            let dummy = 0
            _ = dummy
            {
                let dummy = 0
                _ = dummy
            }
            {
                let dummy = 0
                _ = dummy
            }
            {
                let dummy = 0
                _ = dummy
            }
            {
                let dummy = 0
                _ = dummy
            }
            {
                let dummy = 0
                _ = dummy
                assert(i5 == 5, "good")
            }
        }
        6 => {
            let dummy = 0
            _ = dummy
            {
                let dummy = 0
                _ = dummy
            }
            {
                let dummy = 0
                _ = dummy
            }
            {
                let dummy = 0
                _ = dummy
            }
            {
                let dummy = 0
                _ = dummy
                assert(i5 == 5, "good")
            }
        }
        7 => {
            let dummy = 0
            _ = dummy
            {
                let dummy = 0
                _ = dummy
            }
            {
                let dummy = 0
                _ = dummy
            }
            {
                let dummy = 0
                _ = dummy
                assert(i5 == 5, "good")
            }
        }
        8 => {
            let dummy = 0
            _ = dummy
            {
                let dummy = 0
                _ = dummy
            }
            {
                let dummy = 0
                _ = dummy
                assert(i5 == 5, "good")
            }
        }
        9 => {
            let dummy = 0
            _ = dummy
            {
                let dummy = 0
                _ = dummy
                assert(i5 == 5, "good")
            }
        }
        _ => {
            let dummy = 0
            _ = dummy
            assert(i5 == 5, "good")
        }
    }
    let mutable fired = false
    when i5 is {
        0 => {
            let dummy = 0
            _ = dummy
            {
                let dummy = 0
                _ = dummy
            }
            {
                let dummy = 0
                _ = dummy
            }
            {
                let dummy = 0
                _ = dummy
            }
            {
                let dummy = 0
                _ = dummy
                assert(false, "4")
            }
        }
        1 => {
            let dummy = 0
            _ = dummy
            {
                let dummy = 0
                _ = dummy
            }
            {
                let dummy = 0
                _ = dummy
            }
            {
                let dummy = 0
                _ = dummy
                assert(false, "4")
            }
        }
        2 => {
            let dummy = 0
            _ = dummy
            {
                let dummy = 0
                _ = dummy
            }
            {
                let dummy = 0
                _ = dummy
                assert(false, "4")
            }
        }
        3 => {
            let dummy = 0
            _ = dummy
            {
                let dummy = 0
                _ = dummy
                assert(false, "4")
            }
        }
        4 => {
            let dummy = 0
            _ = dummy
            assert(false, "4")
        }
        5 => {
            let dummy = 0
            _ = dummy
            {
                let dummy = 0
                _ = dummy
            }
            {
                let dummy = 0
                _ = dummy
            }
            {
                let dummy = 0
                _ = dummy
            }
            {
                let dummy = 0
                _ = dummy
            }
            {
                let dummy = 0
                _ = dummy
                fired = not fired
                assert(i5 == 5, "good")
            }
        }
        6 => {
            let dummy = 0
            _ = dummy
            {
                let dummy = 0
                _ = dummy
            }
            {
                let dummy = 0
                _ = dummy
            }
            {
                let dummy = 0
                _ = dummy
            }
            {
                let dummy = 0
                _ = dummy
                fired = not fired
                assert(i5 == 5, "good")
            }
        }
        7 => {
            let dummy = 0
            _ = dummy
            {
                let dummy = 0
                _ = dummy
            }
            {
                let dummy = 0
                _ = dummy
            }
            {
                let dummy = 0
                _ = dummy
                fired = not fired
                assert(i5 == 5, "good")
            }
        }
        8 => {
            let dummy = 0
            _ = dummy
            {
                let dummy = 0
                _ = dummy
            }
            {
                let dummy = 0
                _ = dummy
                fired = not fired
                assert(i5 == 5, "good")
            }
        }
        9 => {
            let dummy = 0
            _ = dummy
            {
                let dummy = 0
                _ = dummy
                fired = not fired
                assert(i5 == 5, "good")
            }
        }
        _ => {
            let dummy = 0
            _ = dummy
            fired = not fired
            assert(i5 == 5, "good")
        }
    }
    assert(fired, "fired")
    let mutable count = 0
    when i5 is {
        0 => {
            count = count + 1
            {
                count = count + 1
            }
            {
                count = count + 1
            }
            {
                count = count + 1
            }
            {
                count = count + 1
                assert(false, "4")
            }
        }
        1 => {
            count = count + 1
            {
                count = count + 1
            }
            {
                count = count + 1
            }
            {
                count = count + 1
                assert(false, "4")
            }
        }
        2 => {
            count = count + 1
            {
                count = count + 1
            }
            {
                count = count + 1
                assert(false, "4")
            }
        }
        3 => {
            count = count + 1
            {
                count = count + 1
                assert(false, "4")
            }
        }
        4 => {
            count = count + 1
            assert(false, "4")
        }
        5 => {
            count = count + 1
            {
                count = count + 1
            }
            {
                count = count + 1
            }
            {
                count = count + 1
            }
            {
                count = count + 1
            }
            {
                assert(i5 == count, "good")
            }
        }
        6 => {
            count = count + 1
            {
                count = count + 1
            }
            {
                count = count + 1
            }
            {
                count = count + 1
            }
            {
                assert(i5 == count, "good")
            }
        }
        7 => {
            count = count + 1
            {
                count = count + 1
            }
            {
                count = count + 1
            }
            {
                assert(i5 == count, "good")
            }
        }
        8 => {
            count = count + 1
            {
                count = count + 1
            }
            {
                assert(i5 == count, "good")
            }
        }
        9 => {
            count = count + 1
            {
                assert(i5 == count, "good")
            }
        }
        _ => {
            assert(i5 == count, "good")
        }
    }
    assert(fired, "fired")
    when hello is {
        "wowie" => {
            assert(false, "wowie")
        }
        "hello" => {
            assert(true, "hello")
        }
        "jumpn" => {
            assert(false, "jumpn")
        }
        _ => {
            assert(false, "default")
        }
    }
    fired = false
    {
        let i = i5 + 2
        when i is {
            i7 => {
                fired = true
            }
            _ => {
                assert(false, "fail")
            }
        }
    }
    assert(fired, "var")
    {
        let f = function() {
        }
        when f is {
            nil => {
                assert(false, "f should not be nil")
            }
            _ => {
            }
        }
    }
    {
        let m = ({integer: integer})::new()
        when m is {
            nil => {
                assert(false, "m should not be nil")
            }
            _ => {
            }
        }
    }
    {
        let a = ([integer])::with_length(1)
        when a is {
            nil => {
                assert(false, "m should not be nil")
            }
            _ => {
            }
        }
    }
    {
        let i = "hello" as any
        when i is {
            42 => {
                assert(false, "i should be \"hello\"")
            }
            "hello" => {
                assert(true, "hello")
            }
            _ => {
                assert(false, "i should be \"hello\"")
            }
        }
    }
    {
        let i = true as any
        when {
            i => {
                assert(true, "true")
            }
            false => {
                assert(false, "i should be true")
            }
            _ => {
                assert(false, "i should be true")
            }
        }
    }
    // switch on interface with constant cases differing by type.
    // was rejected by compiler: see issue 4781
    type T = integer
    type B = boolean
    type F = float
    type S = string
    {
        let i = 1.0 as float as any
        when i is {
            nil => {
                assert(false, "i should be float64(1.0)")
            }
            nil as &integer => {
                assert(false, "i should be float64(1.0)")
            }
            1 => {
                assert(false, "i should be float64(1.0)")
            }
            1 as T => {
                assert(false, "i should be float64(1.0)")
            }
            1.0 as F => {
                assert(false, "i should be float64(1.0)")
            }
            1.0 => {
                assert(true, "true")
            }
            "hello" => {
                assert(false, "i should be float64(1.0)")
            }
            "hello" as S => {
                assert(false, "i should be float64(1.0)")
            }
            true | false as B => {
                assert(false, "i should be float64(1.0)")
            }
            false | true as B => {
                assert(false, "i should be float64(1.0)")
            }
        }
    }
    {
        let ar = ([integer; 3]) { 1, 2, 3 }
        when ar is {
            ([integer; 3]) { 1, 2, 3 } => {
                assert(true, "[1 2 3]")
            }
            ([integer; 3]) { 4, 5, 6 } => {
                assert(false, "ar should be [1 2 3]")
            }
            _ => {
                assert(false, "ar should be [1 2 3]")
            }
        }
    }
    {
        let c1 = Channel<integer>::new()
        let c2 = Channel<integer>::new()
        when c1 is {
            nil => {
                assert(false, "c1 did not match itself")
            }
            c2 => {
                assert(false, "c1 did not match itself")
            }
            c1 => {
                assert(true, "chan")
            }
            _ => {
                assert(false, "c1 did not match itself")
            }
        }
    }
    when {
    }
    fired = false
    when {
        _ => {
            fired = true
        }
    }
    assert(fired, "fail")
    count = 0
    when {
        false => {
            count += 1
        }
        _ => {
            count += 1
            {
                count += 1
            }
        }
    }
    assert(count == 2, "fail")
    count = 0
    when i5 is {
        5 => {
            count += 1
            {
                count += 1
            }
        }
        6 => {
            count += 1
        }
        _ => {
            count += 1
        }
    }
    assert(count == 2, "fail")
    let i = 0
    {
        let x = 5
        when {
            i < x => {
                os::exit(0)
            }
            i == x => {
            }
            i > x => {
                os::exit(1)
            }
        }
    }
    when nil as &integer is {
        nil => {
        }
        nil as any => {
            assert(false, "case any(nil) matched")
        }
        _ => {
            assert(false, "default matched")
        }
    }
}

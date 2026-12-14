// run
// Copyright 2009 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.
// Test simple select.

// X 0.0.1 — test/chan/select.x
module main

let mutable counter: uint

let mutable shift: uint

export function get_value() -> uint {
    counter += 1
    return 1 << shift
}

export function send(mutable a: Channel<uint>, mutable b: Channel<uint>) -> integer {
    let mutable i: integer = 0
    label 'loop:
    loop {
        wait race {
            a.send(get_value()) => {
                i += 1
                a = nil
            }
            b.send(get_value()) => {
                i += 1
                b = nil
            }
            _ => {
                break 'loop
            }
        }
        shift += 1
    }
    return i
}

function main() {
    let a = Channel<uint>::new(1)
    let b = Channel<uint>::new(1)
    {
        let v = send(a, b)
        if v != 2 {
            println("Send returned", v, "!= 2")
            panic("fail")
        }
    }
    {
        let av = a.receive()
        let bv = b.receive()
        if av | bv != 3 {
            println("bad values", av, bv)
            panic("fail")
        }
    }
    {
        let v = send(a, nil)
        if v != 1 {
            println("Send returned", v, "!= 1")
            panic("fail")
        }
    }
    if counter != 10 {
        println("counter is", counter, "!= 10")
        panic("fail")
    }
}

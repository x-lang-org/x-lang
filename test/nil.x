// run
// Copyright 2009 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.
// Test nil.

// X 0.0.1 — test/nil.x
module main

import fmt
import time

export struct T {
    i: integer,
}

export interface IN {}

function main() {
    let mutable i: &integer = nil
    let mutable f: &float32 = nil
    let mutable s: &string = nil
    let mutable m: {float32: &integer} = nil
    let mutable c: Channel<integer> = nil
    let mutable t: &T = nil
    let in: IN = nil
    let mutable ta: [IN] = nil
    i = nil
    f = nil
    s = nil
    m = nil
    c = nil
    t = nil
    i = nil
    ta = ([IN])::with_length(1)
    ta[0] = nil
    (_, _, _, _, _, _, _, _) = (i, f, s, m, c, t, in, ta)
    arraytest()
    chantest()
    maptest()
    slicetest()
}

function should_panic(f: () -> unit) {
    defer function() {
        if recover() == nil {
            panic("not panicking")
        }
    }()
    f()
}

function should_block(f: () -> unit) {
    concurrently { function() {
        f()
        panic("did not block")
    }() }
    time::sleep(1e7)
}

function arraytest() {
    let p: &[integer; 10] = nil
    let mutable s = 0
    for i in 0..<p.length() {
        s += i
    }
    if s != 45 {
        panic(s)
    }
    s = 0
    {
        let mutable i = 0
        while i < p.length() {
            s += i
            i += 1
        }
    }
    if s != 45 {
        panic(s)
    }
    should_panic(function() {
        for (i, v) in p {
            s += i + v
        }
    })
    should_panic(function() {
        {
            let mutable i = 0
            while i < p.length() {
                s += p[i]
                i += 1
            }
        }
    })
}

function chantest() {
    let ch: Channel<integer> = nil
    should_block(function() {
        ch.send(1)
    })
    should_block(function() {
        ch.receive()
    })
    should_block(function() {
        let (x, ok) = ch.receive()
        println(x, ok)
    })
    if ch.length() != 0 {
        panic(ch.length())
    }
    if ch.capacity() != 0 {
        panic(ch.capacity())
    }
}

function maptest() {
    let mutable m: {integer: integer} = nil
    if m.length() != 0 {
        panic(m.length())
    }
    if m[1] != 0 {
        panic(m[1])
    }
    {
        let (x, ok) = m[1]
        if x != 0 or ok {
            panic(fmt::sprint(x, ok))
        }
    }
    for (k, v) in m {
        panic(k)
        panic(v)
    }
    m.remove(2)
    should_panic(function() {
        m[2] = 3
    })
}

function slicetest() {
    let mutable x: [integer] = nil
    if x.length() != 0 {
        panic(x.length())
    }
    if x.capacity() != 0 {
        panic(x.capacity())
    }
    let mutable s: integer = 0
    should_panic(function() {
        s += x[1]
    })
    should_panic(function() {
        x[2] = s
    })
}

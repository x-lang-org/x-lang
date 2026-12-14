// run
// Copyright 2009 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// X 0.0.1 — test/escape.x
module main

let bad = false

let allptr = ([&integer])::with_capacity(100)

function noalias(mutable p: &integer, mutable q: &integer, s: string) {
    let mutable n = allptr.length()
    *p = -(n + 1)
    *q = -(n + 2)
    allptr = allptr[0..<n + 2]
    allptr[n] = p
    allptr[n + 1] = q
    n += 2
    {
        let mutable i = 0
        while i < n {
            if allptr[i] != nil and *allptr[i] != -(i + 1) {
                println("aliased pointers", -(i + 1), *allptr[i], "after", s)
                allptr[i] = nil
                bad = true
            }
            i += 1
        }
    }
}

function val(p: &integer, q: &integer, v: integer, s: string) {
    if *p != v {
        println("wrong value want", v, "got", *p, "after", s)
        bad = true
    }
    if *q != v + 1 {
        println("wrong value want", v + 1, "got", *q, "after", s)
        bad = true
    }
}

function chk(p: &integer, q: &integer, v: integer, s: string) {
    val(p, q, v, s)
    noalias(p, q, s)
}

function chkalias(p: &integer, q: &integer, v: integer, s: string) {
    if p != q {
        println("want aliased pointers but got different after", s)
        bad = true
    }
    if *q != v + 1 {
        println("wrong value want", v + 1, "got", *q, "after", s)
        bad = true
    }
}

function i_escapes(x: integer) -> &integer {
    let mutable i: integer = 0
    i = x
    return &i
}

function j_escapes(x: integer) -> &integer {
    let mutable j: integer = x
    j = x
    return &j
}

function k_escapes(x: integer) -> &integer {
    let mutable k = x
    return &k
}

function in_escapes(mutable x: integer) -> &integer {
    return &x
}

function send(c: Channel<integer>, x: integer) {
    c.send(x)
}

function select_escapes(x: integer) -> &integer {
    let c = Channel<integer>::new()
    concurrently { send(c, x) }
    wait race {
        let mutable req = c.receive() => {
            return &req
        }
    }
    return nil
}

function select_escapes1(x: integer, y: integer) -> (&integer, &integer) {
    let c = Channel<integer>::new()
    let mutable a: [integer; 2] = ([integer; 2])::zero()
    let mutable p: [&integer; 2] = ([&integer; 2])::zero()
    a[0] = x
    a[1] = y
    {
        let mutable i = 0
        while i < 2 {
            concurrently { send(c, a[i]) }
            wait race {
                let mutable req = c.receive() => {
                    p[i] = &req
                }
            }
            i += 1
        }
    }
    return (p[0], p[1])
}

function range_escapes(x: integer) -> &integer {
    let mutable a: [integer; 1] = ([integer; 1])::zero()
    a[0] = x
    for v in a {
        return &v
    }
    return nil
}

// *is* aliased
function range_escapes2(x: integer, y: integer) -> (&integer, &integer) {
    let mutable a: [integer; 2] = ([integer; 2])::zero()
    let mutable p: [&integer; 2] = ([&integer; 2])::zero()
    a[0] = x
    a[1] = y
    let mutable k: integer = 0
    let mutable v: integer = 0
    for (_range_k, _range_v) in a {
        k = _range_k
        v = _range_v
        p[k] = &v
    }
    return (p[0], p[1])
}

// *is* aliased
function for_escapes2(x: integer, y: integer) -> (&integer, &integer) {
    let mutable p: [&integer; 2] = ([&integer; 2])::zero()
    let mutable n = 0
    let mutable i = x
    while n < 2 {
        p[n] = &i
        n += 1
        i = y
    }
    return (p[0], p[1])
}

function for_escapes3(x: integer, y: integer) -> (&integer, &integer) {
    let mutable f: [() -> &integer; 2] = ([() -> &integer; 2])::zero()
    let mutable n = 0
    {
        let mutable i = x
        while n < 2 {
            let mutable p = &integer::zero()
            *p = i
            f[n] = function() -> &integer {
                return p
            }
            n += 1
            i = y
        }
    }
    return (f[0](), f[1]())
}

function out_escapes(i: integer) -> (integer, &integer) {
    let mutable x: integer = 0
    let mutable p: &integer = nil
    x = i
    p = &x
    return (x, p)
}

function out_escapes_2(i: integer) -> (integer, &integer) {
    let mutable x: integer = 0
    x = i
    return (x, &x)
}

function defer1(i: integer) -> integer {
    let mutable x: integer = 0
    let c = Channel<integer>::new()
    concurrently { function() {
        x = i
        c.send(1)
    }() }
    c.receive()
    return x
}

function main() {
    let mutable p = i_escapes(1)
    let mutable q = i_escapes(2)
    chk(p, q, 1, "i_escapes")
    (p, q) = (j_escapes(3), j_escapes(4))
    chk(p, q, 3, "j_escapes")
    (p, q) = (k_escapes(5), k_escapes(6))
    chk(p, q, 5, "k_escapes")
    (p, q) = (in_escapes(7), in_escapes(8))
    chk(p, q, 7, "in_escapes")
    (p, q) = (select_escapes(9), select_escapes(10))
    chk(p, q, 9, "select_escapes")
    (p, q) = select_escapes1(11, 12)
    chk(p, q, 11, "select_escapes1")
    (p, q) = (range_escapes(13), range_escapes(14))
    chk(p, q, 13, "range_escapes")
    (p, q) = range_escapes2(101, 102)
    chkalias(p, q, 101, "range_escapes2")
    (p, q) = for_escapes2(103, 104)
    chkalias(p, q, 103, "for_escapes2")
    (p, q) = for_escapes3(105, 106)
    chk(p, q, 105, "for_escapes3")
    (_, p) = out_escapes(15)
    (_, q) = out_escapes(16)
    chk(p, q, 15, "out_escapes")
    (_, p) = out_escapes_2(17)
    (_, q) = out_escapes_2(18)
    chk(p, q, 17, "out_escapes_2")
    let x = defer1(20)
    if x != 20 {
        println("defer failed", x)
        bad = true
    }
    if bad {
        panic("BUG: no escape")
    }
}

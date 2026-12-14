// run
// Copyright 2010 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.
// Test variadic functions and calls (dot-dot-dot).

// X 0.0.1 — test/ddd.x
module main

function sum(args: [integer]...) -> integer {
    let mutable s = 0
    for v in args {
        s += v
    }
    return s
}

function sum_c(args: [integer]...) -> integer {
    return function() -> integer {
        return sum(args...)
    }()
}

let sum_d = function(args: [integer]...) -> integer {
    return sum(args...)
}

let sum_e = function() -> ([integer]) -> integer {
    return function(args: [integer]...) -> integer {
        return sum(args...)
    }
}()

let sum_f = function(args: [integer]...) -> () -> integer {
    return function() -> integer {
        return sum(args...)
    }
}

function sum_a(args: [integer]) -> integer {
    let mutable s = 0
    for v in args {
        s += v
    }
    return s
}

function sum_b(args: [integer]) -> integer {
    return sum(args...)
}

function sum2(args: [integer]...) -> integer {
    return 2 * sum(args...)
}

function sum3(args: [integer]...) -> integer {
    return 3 * sum_a(args)
}

function sum4(args: [integer]...) -> integer {
    return 4 * sum_b(args)
}

function intersum(args: [any]...) -> integer {
    let mutable s = 0
    for v in args {
        s += assert_as<integer>(v)
    }
    return s
}

export type T = [T]

function ln(args: [T]...) -> integer {
    return args.length()
}

function ln2(args: [T]...) -> integer {
    return 2 * ln(args...)
}

export function (&T).sum(args: [integer]...) -> integer {
    return sum(args...)
}

export struct U {
    export t: &T,
}

export function (self_recv: U).sum(args: integer...) -> integer {
    return self_recv.t.sum(args...)
}

export interface I {
    function sum(_: [integer]...) -> integer
}

function main() {
    {
        let x = sum(1, 2, 3)
        if x != 6 {
            println("sum 6", x)
            panic("fail")
        }
    }
    {
        let x = sum()
        if x != 0 {
            println("sum 0", x)
            panic("fail")
        }
    }
    {
        let x = sum(10)
        if x != 10 {
            println("sum 10", x)
            panic("fail")
        }
    }
    {
        let x = sum(1, 8)
        if x != 9 {
            println("sum 9", x)
            panic("fail")
        }
    }
    {
        let x = sum_c(4, 5, 6)
        if x != 15 {
            println("sumC 15", x)
            panic("fail")
        }
    }
    {
        let x = sum_d(4, 5, 7)
        if x != 16 {
            println("sumD 16", x)
            panic("fail")
        }
    }
    {
        let x = sum_e(4, 5, 8)
        if x != 17 {
            println("sumE 17", x)
            panic("fail")
        }
    }
    {
        let x = sum_f(4, 5, 9)()
        if x != 18 {
            println("sumF 18", x)
            panic("fail")
        }
    }
    {
        let x = sum2(1, 2, 3)
        if x != 2 * 6 {
            println("sum 6", x)
            panic("fail")
        }
    }
    {
        let x = sum2()
        if x != 2 * 0 {
            println("sum 0", x)
            panic("fail")
        }
    }
    {
        let x = sum2(10)
        if x != 2 * 10 {
            println("sum 10", x)
            panic("fail")
        }
    }
    {
        let x = sum2(1, 8)
        if x != 2 * 9 {
            println("sum 9", x)
            panic("fail")
        }
    }
    {
        let x = sum3(1, 2, 3)
        if x != 3 * 6 {
            println("sum 6", x)
            panic("fail")
        }
    }
    {
        let x = sum3()
        if x != 3 * 0 {
            println("sum 0", x)
            panic("fail")
        }
    }
    {
        let x = sum3(10)
        if x != 3 * 10 {
            println("sum 10", x)
            panic("fail")
        }
    }
    {
        let x = sum3(1, 8)
        if x != 3 * 9 {
            println("sum 9", x)
            panic("fail")
        }
    }
    {
        let x = sum4(1, 2, 3)
        if x != 4 * 6 {
            println("sum 6", x)
            panic("fail")
        }
    }
    {
        let x = sum4()
        if x != 4 * 0 {
            println("sum 0", x)
            panic("fail")
        }
    }
    {
        let x = sum4(10)
        if x != 4 * 10 {
            println("sum 10", x)
            panic("fail")
        }
    }
    {
        let x = sum4(1, 8)
        if x != 4 * 9 {
            println("sum 9", x)
            panic("fail")
        }
    }
    {
        let x = intersum(1, 2, 3)
        if x != 6 {
            println("intersum 6", x)
            panic("fail")
        }
    }
    {
        let x = intersum()
        if x != 0 {
            println("intersum 0", x)
            panic("fail")
        }
    }
    {
        let x = intersum(10)
        if x != 10 {
            println("intersum 10", x)
            panic("fail")
        }
    }
    {
        let x = intersum(1, 8)
        if x != 9 {
            println("intersum 9", x)
            panic("fail")
        }
    }
    {
        let x = ln(nil, nil, nil)
        if x != 3 {
            println("ln 3", x)
            panic("fail")
        }
    }
    {
        let x = ln(nil as [T])
        if x != 1 {
            println("ln 1", x)
            panic("fail")
        }
    }
    {
        let x = ln2(nil, nil, nil)
        if x != 2 * 3 {
            println("ln2 3", x)
            panic("fail")
        }
    }
    {
        let x = ln2(nil as [T])
        if x != 2 * 1 {
            println("ln2 1", x)
            panic("fail")
        }
    }
    {
        let x = (nil as &T).sum(1, 3, 5, 7)
        if x != 16 {
            println("(*T)(nil).Sum", x)
            panic("fail")
        }
    }
    {
        let x = (&T)::sum(nil, 1, 3, 5, 6)
        if x != 15 {
            println("(*T).Sum", x)
            panic("fail")
        }
    }
    {
        let x = (&U {}).t.sum(1, 3, 5, 5)
        if x != 14 {
            println("(&U{}).Sum", x)
            panic("fail")
        }
    }
    let mutable u = U {}
    {
        let x = u.t.sum(1, 3, 5, 4)
        if x != 13 {
            println("u.Sum", x)
            panic("fail")
        }
    }
    {
        let x = (&u).t.sum(1, 3, 5, 3)
        if x != 12 {
            println("(&u).Sum", x)
            panic("fail")
        }
    }
    let mutable i: interface { function sum(_: [integer]...) -> integer } = &u
    {
        let x = i.sum(2, 3, 5, 7)
        if x != 17 {
            println("i(=&u).Sum", x)
            panic("fail")
        }
    }
    i = u
    {
        let x = i.sum(2, 3, 5, 6)
        if x != 16 {
            println("i(=u).Sum", x)
            panic("fail")
        }
    }
    let mutable s = struct { export i: I } {}
    s.i = &u
    {
        let x = s.i.sum(2, 3, 5, 8)
        if x != 18 {
            println("s{&u}.Sum", x)
            panic("fail")
        }
    }
    {
        let x = (&U)::sum(&U {}, 1, 3, 5, 2)
        if x != 11 {
            println("(*U).Sum", x)
            panic("fail")
        }
    }
    {
        let x = U::sum(U {}, 1, 3, 5, 1)
        if x != 10 {
            println("U.Sum", x)
            panic("fail")
        }
    }
}

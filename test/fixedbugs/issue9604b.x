// runoutput
// Copyright 2015 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.
// terribly slow on wasm
//x:build !wasm

// X 0.0.1 — test/fixedbugs/issue9604b.x
module main

import fmt
import math.big
import unsafe

let one = big::new_int(1)

struct Type {
    name: string,
    bits: uint,
    signed: boolean,
}

// Type.testvalues returns a list of all test values for this type.
function (t: &Type).testvalues() -> [&big::Int] {
    let mutable a: [&big::Int] = nil
    a = a.appending(big::new_int(0))
    a = a.appending(big::new_int(1))
    a = a.appending(big::new_int(2))
    if t.signed {
        a = a.appending(big::new_int(-1))
        a = a.appending(big::new_int(-2))
        let mutable r = big::new_int(1)
        a = a.appending(r.lsh(r, t.bits - 1).sub(r, big::new_int(1)))
        r = big::new_int(1)
        a = a.appending(r.lsh(r, t.bits - 1).sub(r, big::new_int(2)))
        r = big::new_int(1)
        a = a.appending(r.lsh(r, t.bits - 1).neg(r))
        r = big::new_int(1)
        a = a.appending(r.lsh(r, t.bits - 1).neg(r).add(r, big::new_int(1)))
    } else {
        let mutable r = big::new_int(1)
        a = a.appending(r.lsh(r, t.bits).sub(r, big::new_int(1)))
        r = big::new_int(1)
        a = a.appending(r.lsh(r, t.bits).sub(r, big::new_int(2)))
    }
    return a
}

// Type.trunc truncates a value to the range of the given type.
function (t: &Type).trunc(x: &big::Int) -> &big::Int {
    let mutable r = &big::Int {}
    let mutable m = &big::Int {}
    m.lsh(one, t.bits)
    m.sub(m, one)
    r.and(x, m)
    if t.signed and r.bit((t.bits as integer) - 1) == 1 {
        m.neg(one)
        m.lsh(m, t.bits)
        r.or(r, m)
    }
    return r
}

let types: [Type] = [
    Type { name: "byte", bits: 8, signed: false },
    Type { name: "int8", bits: 8, signed: true },
    Type { name: "uint8", bits: 8, signed: false },
    Type { name: "rune", bits: 32, signed: true },
    Type { name: "int16", bits: 16, signed: true },
    Type { name: "uint16", bits: 16, signed: false },
    Type { name: "int32", bits: 32, signed: true },
    Type { name: "uint32", bits: 32, signed: false },
    Type { name: "int64", bits: 64, signed: true },
    Type { name: "uint64", bits: 64, signed: false },
    Type { name: "int", bits: 8 * (unsafe::sizeof(0 as integer) as uint), signed: true },
    Type { name: "uint", bits: 8 * (unsafe::sizeof(0 as uint) as uint), signed: false },
    Type { name: "uintptr", bits: 8 * (unsafe::sizeof(nil as &byte) as uint), signed: false }
]

struct Binop {
    name: string,
    eval: (&big::Int, &big::Int) -> &big::Int,
}

let binops: [Binop] = [Binop { name: "+", eval: function(x: &big::Int, y: &big::Int) -> &big::Int {
    return (&big::Int {}).add(x, y)
} }, Binop { name: "-", eval: function(x: &big::Int, y: &big::Int) -> &big::Int {
    return (&big::Int {}).sub(x, y)
} }, Binop { name: "*", eval: function(x: &big::Int, y: &big::Int) -> &big::Int {
    return (&big::Int {}).mul(x, y)
} }, Binop { name: "/", eval: function(x: &big::Int, y: &big::Int) -> &big::Int {
    return (&big::Int {}).quo(x, y)
} }, Binop { name: "%", eval: function(x: &big::Int, y: &big::Int) -> &big::Int {
    return (&big::Int {}).rem(x, y)
} }, Binop { name: "&", eval: function(x: &big::Int, y: &big::Int) -> &big::Int {
    return (&big::Int {}).and(x, y)
} }, Binop { name: "|", eval: function(x: &big::Int, y: &big::Int) -> &big::Int {
    return (&big::Int {}).or(x, y)
} }, Binop { name: "^", eval: function(x: &big::Int, y: &big::Int) -> &big::Int {
    return (&big::Int {}).xor(x, y)
} }, Binop { name: "&^", eval: function(x: &big::Int, y: &big::Int) -> &big::Int {
    return (&big::Int {}).and_not(x, y)
} }]

struct Unop {
    name: string,
    eval: (&big::Int) -> &big::Int,
}

let unops: [Unop] = [Unop { name: "+", eval: function(x: &big::Int) -> &big::Int {
    return (&big::Int {}).set(x)
} }, Unop { name: "-", eval: function(x: &big::Int) -> &big::Int {
    return (&big::Int {}).neg(x)
} }, Unop { name: "^", eval: function(x: &big::Int) -> &big::Int {
    return (&big::Int {}).not(x)
} }]

struct Shiftop {
    name: string,
    eval: (&big::Int, uint) -> &big::Int,
}

let shiftops: [Shiftop] = [Shiftop { name: "<<", eval: function(x: &big::Int, i: uint) -> &big::Int {
    return (&big::Int {}).lsh(x, i)
} }, Shiftop { name: ">>", eval: function(x: &big::Int, i: uint) -> &big::Int {
    return (&big::Int {}).rsh(x, i)
} }]

// valname returns the name of n as can be used as part of a variable name.
function valname(n: &big::Int) -> string {
    let mutable s = fmt::sprintf("%d", n)
    if s[0] == '-' {
        s = "neg" + s[1..]
    }
    return s
}

function main() {
    fmt::println("package main")
    for t in types {
        for n in t.testvalues() {
            fmt::printf("var %s_%s %s = %d\n", t.name, valname(n), t.name, n)
        }
    }
    fmt::println("func main() {")
    for t in types {
        for op in binops {
            for x in t.testvalues() {
                for y in t.testvalues() {
                    if (op.name == "/" or op.name == "%") and y.sign() == 0 {
                        continue
                    }
                    let r = t.trunc(op.eval(x, y))
                    let eqn = fmt::sprintf("%s_%s %s %s_%s != %d", t.name, valname(x), op.name, t.name, valname(y), r)
                    fmt::printf("\tif %s { println(\"bad: %s\") }\n", eqn, eqn)
                }
            }
        }
        for op in unops {
            for x in t.testvalues() {
                let r = t.trunc(op.eval(x))
                let eqn = fmt::sprintf("%s %s_%s != %d", op.name, t.name, valname(x), r)
                fmt::printf("\tif %s { println(\"bad: %s\") }\n", eqn, eqn)
            }
        }
        for op in shiftops {
            for x in t.testvalues() {
                for i in [0, 1, t.bits - 2, t.bits - 1, t.bits, t.bits + 1] {
                    let r = t.trunc(op.eval(x, i))
                    let eqn = fmt::sprintf("%s_%s %s %d != %d", t.name, valname(x), op.name, i, r)
                    fmt::printf("\tif %s { println(\"bad: %s\") }\n", eqn, eqn)
                }
            }
        }
    }
    fmt::println("}")
}

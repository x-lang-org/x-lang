// run
// Copyright 2013 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.
// Test division of variables. Generate many test cases,
// compute correct answer using shift and subtract,
// and then compare against results from division and
// modulus operators.
//
// Primarily useful for testing software div/mod.

// X 0.0.1 — test/divmod.x
module main

const LONG = false

function main() {
    if LONG {
        gen2(3, 64, 2, 64, checkdiv1)
        println(ntest)
    } else {
        gen2(2, 64, 1, 64, checkdiv1)
    }
}

// generate all uint64 values x where x has at most n bits set in the low w
// and call f(x) for each.
function gen1(n: integer, w: integer, f: (uint64) -> unit) {
    gen(0, 0, n, w - 1, f)
}

function gen(val: uint64, nbits: integer, maxbits: integer, pos: integer, f: (uint64) -> unit) {
    if pos < 0 {
        f(val)
        return
    }
    gen(val, nbits, maxbits, pos - 1, f)
    if nbits < maxbits {
        gen(val | (1 << (pos as uint)), nbits + 1, maxbits, pos - 1, f)
    }
}

// generate all uint64 values x, y where x has at most n1 bits set in the low w1
// and y has at most n2 bits set in the low w2 and call f(x, y) for each.
function gen2(n1: integer, w1: integer, n2: integer, w2: integer, f: (uint64, uint64) -> unit) {
    gen1(n1, w1, function(x: uint64) {
        gen1(n2, w2, function(y: uint64) {
            f(x, y)
        })
    })
}

// x and y are uint64s with at most 2 bits set.
// Check those values and values above and below,
// along with bitwise inversions of the same (done in checkdiv2).
function checkdiv1(x: uint64, y: uint64) {
    checkdiv2(x, y)
    if x & 1 == 0 {
        checkdiv2(x + 1, y)
        checkdiv2(x - 1, y)
    }
    if y & 1 == 0 {
        checkdiv2(x, y - 1)
        checkdiv2(x, y + 1)
        if x & 1 == 0 {
            checkdiv2(x + 1, y - 1)
            checkdiv2(x - 1, y - 1)
            checkdiv2(x - 1, y + 1)
            checkdiv2(x + 1, y + 1)
        }
    }
}

function checkdiv2(x: uint64, y: uint64) {
    checkdiv3(x, y)
    checkdiv3(~x, y)
    checkdiv3(x, ~y)
    checkdiv3(~x, ~y)
}

let ntest: int64 = 0

function checkdiv3(x: uint64, y: uint64) {
    ntest += 1
    if ntest & (ntest - 1) == 0 and LONG {
        println(ntest, "...")
    }
    checkuint64(x, y)
    if (x as uint32 as uint64 == x or (~x) as uint32 as uint64 == ~x) and (y as uint32 as uint64 == y or (~y) as uint32 as uint64 == ~y) {
        checkuint32(x as uint32, y as uint32)
    }
    if (x as uint16 as uint64 == x or (~x) as uint16 as uint64 == ~x) and (y as uint16 as uint64 == y or (~y) as uint16 as uint64 == ~y) {
        checkuint16(x as uint16, y as uint16)
    }
    if (x as uint8 as uint64 == x or (~x) as uint8 as uint64 == ~x) and (y as uint8 as uint64 == y or (~y) as uint8 as uint64 == ~y) {
        checkuint8(x as uint8, y as uint8)
    }
    let sx = x as int64
    let sy = y as int64
    checkint64(sx, sy)
    if (sx as int32 as int64 == sx or (~sx) as int32 as int64 == ~sx) and (sy as int32 as int64 == sy or (~sy) as int32 as int64 == ~sy) {
        checkint32(sx as int32, sy as int32)
    }
    if (sx as int16 as int64 == sx or (~sx) as int16 as int64 == ~sx) and (sy as int16 as int64 == sy or (~sy) as int16 as int64 == ~sy) {
        checkint16(sx as int16, sy as int16)
    }
    if (sx as int8 as int64 == sx or (~sx) as int8 as int64 == ~sx) and (sy as int8 as int64 == sy or (~sy) as int8 as int64 == ~sy) {
        checkint8(sx as int8, sy as int8)
    }
}

function checkuint(x: uint, y: uint) {
    if y == 0 {
        divzerouint(x, y)
        modzerouint(x, y)
        return
    }
    let (q, r) = udiv(x as uint64, y as uint64)
    let q1 = x / y
    let r1 = x % y
    if q1 != q as uint {
        print("uint(", x, "/", y, ") = ", q1, ", want ", q, "\n")
    }
    if r1 != r as uint {
        print("uint(", x, "%", y, ") = ", r1, ", want ", r, "\n")
    }
}

function checkuint64(x: uint64, y: uint64) {
    if y == 0 {
        divzerouint64(x, y)
        modzerouint64(x, y)
        return
    }
    let (q, r) = udiv(x, y)
    let q1 = x / y
    let r1 = x % y
    if q1 != q {
        print("uint64(", x, "/", y, ") = ", q1, ", want ", q, "\n")
    }
    if r1 != r {
        print("uint64(", x, "%", y, ") = ", r1, ", want ", r, "\n")
    }
}

function checkuint32(x: uint32, y: uint32) {
    if y == 0 {
        divzerouint32(x, y)
        modzerouint32(x, y)
        return
    }
    let (q, r) = udiv(x as uint64, y as uint64)
    let q1 = x / y
    let r1 = x % y
    if q1 != q as uint32 {
        print("uint32(", x, "/", y, ") = ", q1, ", want ", q, "\n")
    }
    if r1 != r as uint32 {
        print("uint32(", x, "%", y, ") = ", r1, ", want ", r, "\n")
    }
}

function checkuint16(x: uint16, y: uint16) {
    if y == 0 {
        divzerouint16(x, y)
        modzerouint16(x, y)
        return
    }
    let (q, r) = udiv(x as uint64, y as uint64)
    let q1 = x / y
    let r1 = x % y
    if q1 != q as uint16 {
        print("uint16(", x, "/", y, ") = ", q1, ", want ", q, "\n")
    }
    if r1 != r as uint16 {
        print("uint16(", x, "%", y, ") = ", r1, ", want ", r, "\n")
    }
}

function checkuint8(x: uint8, y: uint8) {
    if y == 0 {
        divzerouint8(x, y)
        modzerouint8(x, y)
        return
    }
    let (q, r) = udiv(x as uint64, y as uint64)
    let q1 = x / y
    let r1 = x % y
    if q1 != q as uint8 {
        print("uint8(", x, "/", y, ") = ", q1, ", want ", q, "\n")
    }
    if r1 != r as uint8 {
        print("uint8(", x, "%", y, ") = ", r1, ", want ", r, "\n")
    }
}

function checkint(x: integer, y: integer) {
    if y == 0 {
        divzeroint(x, y)
        modzeroint(x, y)
        return
    }
    let (q, r) = idiv(x as int64, y as int64)
    let q1 = x / y
    let r1 = x % y
    if q1 != q as integer {
        print("int(", x, "/", y, ") = ", q1, ", want ", q, "\n")
    }
    if r1 != r as integer {
        print("int(", x, "%", y, ") = ", r1, ", want ", r, "\n")
    }
}

function checkint64(x: int64, y: int64) {
    if y == 0 {
        divzeroint64(x, y)
        modzeroint64(x, y)
        return
    }
    let (q, r) = idiv(x, y)
    let q1 = x / y
    let r1 = x % y
    if q1 != q {
        print("int64(", x, "/", y, ") = ", q1, ", want ", q, "\n")
    }
    if r1 != r {
        print("int64(", x, "%", y, ") = ", r1, ", want ", r, "\n")
    }
}

function checkint32(x: int32, y: int32) {
    if y == 0 {
        divzeroint32(x, y)
        modzeroint32(x, y)
        return
    }
    let (q, r) = idiv(x as int64, y as int64)
    let q1 = x / y
    let r1 = x % y
    if q1 != q as int32 {
        print("int32(", x, "/", y, ") = ", q1, ", want ", q, "\n")
    }
    if r1 != r as int32 {
        print("int32(", x, "%", y, ") = ", r1, ", want ", r, "\n")
    }
}

function checkint16(x: int16, y: int16) {
    if y == 0 {
        divzeroint16(x, y)
        modzeroint16(x, y)
        return
    }
    let (q, r) = idiv(x as int64, y as int64)
    let q1 = x / y
    let r1 = x % y
    if q1 != q as int16 {
        print("int16(", x, "/", y, ") = ", q1, ", want ", q, "\n")
    }
    if r1 != r as int16 {
        print("int16(", x, "%", y, ") = ", r1, ", want ", r, "\n")
    }
}

function checkint8(x: int8, y: int8) {
    if y == 0 {
        divzeroint8(x, y)
        modzeroint8(x, y)
        return
    }
    let (q, r) = idiv(x as int64, y as int64)
    let q1 = x / y
    let r1 = x % y
    if q1 != q as int8 {
        print("int8(", x, "/", y, ") = ", q1, ", want ", q, "\n")
    }
    if r1 != r as int8 {
        print("int8(", x, "%", y, ") = ", r1, ", want ", r, "\n")
    }
}

function divzerouint(x: uint, y: uint) -> uint {
    defer checkudivzero("uint", x as uint64)
    return x / y
}

function divzerouint64(x: uint64, y: uint64) -> uint64 {
    defer checkudivzero("uint64", x as uint64)
    return x / y
}

function divzerouint32(x: uint32, y: uint32) -> uint32 {
    defer checkudivzero("uint32", x as uint64)
    return x / y
}

function divzerouint16(x: uint16, y: uint16) -> uint16 {
    defer checkudivzero("uint16", x as uint64)
    return x / y
}

function divzerouint8(x: uint8, y: uint8) -> uint8 {
    defer checkudivzero("uint8", x as uint64)
    return x / y
}

function checkudivzero(typ: string, x: uint64) {
    if recover() == nil {
        print(typ, "(", x, " / 0) did not panic")
    }
}

function divzeroint(x: integer, y: integer) -> integer {
    defer checkdivzero("int", x as int64)
    return x / y
}

function divzeroint64(x: int64, y: int64) -> int64 {
    defer checkdivzero("int64", x as int64)
    return x / y
}

function divzeroint32(x: int32, y: int32) -> int32 {
    defer checkdivzero("int32", x as int64)
    return x / y
}

function divzeroint16(x: int16, y: int16) -> int16 {
    defer checkdivzero("int16", x as int64)
    return x / y
}

function divzeroint8(x: int8, y: int8) -> int8 {
    defer checkdivzero("int8", x as int64)
    return x / y
}

function checkdivzero(typ: string, x: int64) {
    if recover() == nil {
        print(typ, "(", x, " / 0) did not panic")
    }
}

function modzerouint(x: uint, y: uint) -> uint {
    defer checkumodzero("uint", x as uint64)
    return x % y
}

function modzerouint64(x: uint64, y: uint64) -> uint64 {
    defer checkumodzero("uint64", x as uint64)
    return x % y
}

function modzerouint32(x: uint32, y: uint32) -> uint32 {
    defer checkumodzero("uint32", x as uint64)
    return x % y
}

function modzerouint16(x: uint16, y: uint16) -> uint16 {
    defer checkumodzero("uint16", x as uint64)
    return x % y
}

function modzerouint8(x: uint8, y: uint8) -> uint8 {
    defer checkumodzero("uint8", x as uint64)
    return x % y
}

function checkumodzero(typ: string, x: uint64) {
    if recover() == nil {
        print(typ, "(", x, " % 0) did not panic")
    }
}

function modzeroint(x: integer, y: integer) -> integer {
    defer checkmodzero("int", x as int64)
    return x % y
}

function modzeroint64(x: int64, y: int64) -> int64 {
    defer checkmodzero("int64", x as int64)
    return x % y
}

function modzeroint32(x: int32, y: int32) -> int32 {
    defer checkmodzero("int32", x as int64)
    return x % y
}

function modzeroint16(x: int16, y: int16) -> int16 {
    defer checkmodzero("int16", x as int64)
    return x % y
}

function modzeroint8(x: int8, y: int8) -> int8 {
    defer checkmodzero("int8", x as int64)
    return x % y
}

function checkmodzero(typ: string, x: int64) {
    if recover() == nil {
        print(typ, "(", x, " % 0) did not panic")
    }
}

// unsigned divide and mod using shift and subtract.
function udiv(mutable x: uint64, mutable y: uint64) -> (uint64, uint64) {
    let mutable q: uint64 = 0
    let mutable sh = 0
    while y + y > y and y + y <= x {
        sh += 1
        y <<= 1
    }
    while sh >= 0 {
        q <<= 1
        if x >= y {
            x -= y
            q |= 1
        }
        y >>= 1
        sh -= 1
    }
    return (q, x)
}

// signed divide and mod: do unsigned and adjust signs.
function idiv(x: int64, y: int64) -> (int64, int64) {
    let mutable q: int64 = 0
    let mutable r: int64 = 0
    if x - 1 > x and y == -1 {
        return (x, 0)
    }
    let mutable ux = x as uint64
    let mutable uy = y as uint64
    if x < 0 {
        ux = -ux
    }
    if y < 0 {
        uy = -uy
    }
    let (uq, ur) = udiv(ux, uy)
    q = uq as int64
    r = ur as int64
    if x < 0 {
        r = -r
    }
    if (x < 0) != (y < 0) {
        q = -q
    }
    return (q, r)
}

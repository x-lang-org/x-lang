// run
// Copyright 2009 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.
// Test simultaneous assignment.

// X 0.0.1 — test/simassign.x
module main

let mutable a: integer

let mutable b: integer

let mutable c: integer

let mutable d: integer

let mutable e: integer

let mutable f: integer

let mutable g: integer

let mutable h: integer

let mutable i: integer

function printit() {
    println(a, b, c, d, e, f, g, h, i)
}

function testit(permuteok: boolean) -> boolean {
    if a + b + c + d + e + f + g + h + i != 45 {
        print("sum does not add to 45\n")
        printit()
        return false
    }
    return permuteok or (a == 1 and b == 2 and c == 3 and d == 4 and e == 5 and f == 6 and g == 7 and h == 8 and i == 9)
}

function swap(x: integer, y: integer) -> (integer, integer) {
    return (y, x)
}

function main() {
    a = 1
    b = 2
    c = 3
    d = 4
    e = 5
    f = 6
    g = 7
    h = 8
    i = 9
    if not testit(false) {
        panic("init val\n")
    }
    {
        let mutable z = 0
        while z < 100 {
            (a, b, c, d, e, f, g, h, i) = (b, c, d, a, i, e, f, g, h)
            if not testit(z % 20 != 19) {
                print("on ", z, "th iteration\n")
                printit()
                panic("fail")
            }
            z += 1
        }
    }
    if not testit(false) {
        print("final val\n")
        printit()
        panic("fail")
    }
    (a, b) = swap(1, 2)
    if a != 2 or b != 1 {
        panic("bad swap")
    }
    (a, b) = swap(swap(a, b))
    if a != 2 or b != 1 {
        panic("bad swap")
    }
}

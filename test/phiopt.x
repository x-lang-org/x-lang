// errorcheck -0 -d=ssa/phiopt/debug=3
//x:build amd64 || s390x || arm64
// Copyright 2016 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// X 0.0.1 — test/phiopt.x
module main

//x:noinline
function f0(a: boolean) -> boolean {
    let mutable x = false
    if a {
        x = true
    } else {
        x = false
    }
    return x
}

//x:noinline
function f1(a: boolean) -> boolean {
    let mutable x = false
    if a {
        x = false
    } else {
        x = true
    }
    return x
}

//x:noinline
function f2(a: integer, b: integer) -> boolean {
    let mutable x = true
    if a == b {
        x = false
    }
    return x
}

//x:noinline
function f3(a: integer, b: integer) -> boolean {
    let mutable x = false
    if a == b {
        x = true
    }
    return x
}

//x:noinline
function f4(a: boolean, b: boolean) -> boolean {
    return a or b
}

//x:noinline
function f5or(a: integer, b: boolean) -> boolean {
    let mutable x: boolean = false
    if a == 0 {
        x = true
    } else {
        x = b
    }
    return x
}

//x:noinline
function f5and(a: integer, b: boolean) -> boolean {
    let mutable x: boolean = false
    if a == 0 {
        x = b
    } else {
        x = false
    }
    return x
}

//x:noinline
function f6or(a: integer, b: boolean) -> boolean {
    let mutable x = b
    if a == 0 {
        x = f6or(a, b)
    }
    return x
}

//x:noinline
function f6and(a: integer, b: boolean) -> boolean {
    let mutable x = b
    if a == 0 {
        x = f6and(a, b)
    }
    return x
}

//x:noinline
function f7or(a: boolean, b: boolean) -> boolean {
    return a or b
}

//x:noinline
function f7and(a: boolean, b: boolean) -> boolean {
    return a and b
}

//x:noinline
function f8(mutable s: string) -> (string, boolean) {
    let mutable neg = false
    if s[0] == '-' {
        neg = true
        s = s[1..]
    }
    return (s, neg)
}

let mutable d: integer

//x:noinline
function f9(a: integer, b: integer) -> boolean {
    let mutable c = false
    if a < 0 {
        if b < 0 {
            d = d + 1
        }
        c = true
    }
    return c
}

//x:noinline
function f10and(a: boolean, b: boolean) -> boolean {
    let mutable x: boolean = false
    if a {
        x = b
    } else {
        x = a
    }
    return x
}

//x:noinline
function f11or(a: boolean, b: boolean) -> boolean {
    let mutable x: boolean = false
    if a {
        x = a
    } else {
        x = b
    }
    return x
}

function main() {
}

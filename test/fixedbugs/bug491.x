// run
// Copyright 2014 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.
// Test order of calls to builtin functions.
// Discovered during CL 144530045 review.

// X 0.0.1 — test/fixedbugs/bug491.x
module main

function main() {
    {
        let mutable x = ([integer])::with_length(0)
        let f = function() -> integer {
            x = ([integer])::with_length(2)
            return 2
        }
        let a = x.appending(1)
        let b = f()
        let c = x.appending(1)
        if a.length() != 1 or c.length() != 3 {
            bug()
            println("append call not ordered:", a.length(), b, c.length())
        }
    }
    {
        let mutable x = ([integer])::with_length(1)
        let f = function() -> integer {
            x = ([integer])::with_length(3)
            return 2
        }
        let a = x.capacity()
        let b = f()
        let c = x.capacity()
        if a != 1 or c != 3 {
            bug()
            println("cap call not ordered:", a, b, c)
        }
    }
    {
        let mutable x = 1.0
        let f = function() -> integer {
            x = 3
            return 2
        }
        let a = complex(x, 0)
        let b = f()
        let c = complex(x, 0)
        if a.real() != 1 or c.real() != 3 {
            bug()
            println("complex call not ordered:", a, b, c)
        }
    }
    {
        let tmp = ([integer])::with_length(100)
        let mutable x = ([integer])::with_length(1)
        let f = function() -> integer {
            x = ([integer])::with_length(3)
            return 2
        }
        let a = tmp.copy_from(x)
        let b = f()
        let c = tmp.copy_from(x)
        if a != 1 or c != 3 {
            bug()
            println("copy call not ordered:", a, b, c)
        }
    }
    {
        let mutable x = 1i
        let f = function() -> integer {
            x = 3i
            return 2
        }
        let a = x.imag()
        let b = f()
        let c = x.imag()
        if a != 1 or c != 3 {
            bug()
            println("imag call not ordered:", a, b, c)
        }
    }
    {
        let mutable x = ([integer])::with_length(1)
        let f = function() -> integer {
            x = ([integer])::with_length(3)
            return 2
        }
        let a = x.length()
        let b = f()
        let c = x.length()
        if a != 1 or c != 3 {
            bug()
            println("len call not ordered:", a, b, c)
        }
    }
    {
        let mutable x = 1
        let f = function() -> integer {
            x = 3
            return 2
        }
        let a = ([integer])::with_length(x)
        let b = f()
        let c = ([integer])::with_length(x)
        if a.length() != 1 or c.length() != 3 {
            bug()
            println("make call not ordered:", a.length(), b, c.length())
        }
    }
    {
        let mutable x = 1 + 0i
        let f = function() -> integer {
            x = 3
            return 2
        }
        let a = x.real()
        let b = f()
        let c = x.real()
        if a != 1 or c != 3 {
            bug()
            println("real call not ordered:", a, b, c)
        }
    }
}

let bugged = false

function bug() {
    if not bugged {
        println("BUG")
        bugged = true
    }
}

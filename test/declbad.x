// errorcheck
// Copyright 2009 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.
// Test that incorrect short declarations and redeclarations are detected.
// Does not compile.

// X 0.0.1 — test/declbad.x
module main

function f1() -> integer {
    return 1
}

function f2() -> (float32, integer) {
    return (1, 2)
}

function f3() -> (float32, integer, string) {
    return (1, 2, "3")
}

function main() {
    {
        let mutable i = f1()
        i = f1()
        _ = i
    }
    {
        let (i, mutable f, s) = f3()
        let mutable g: integer = 0
        let mutable t: string = ""
        (f, g, t) = f3()
        (_, _, _, _, _) = (i, f, s, g, t)
    }
    {
        let (mutable i, f, s) = f3()
        let mutable j: float32 = 0.0
        let mutable t: string = ""
        (j, i, t) = f3()
        (_, _, _, _, _) = (i, f, s, j, t)
    }
    {
        let (mutable i, mutable f, s) = f3()
        (i, f) = f2()
        (_, _, _) = (i, f, s)
    }
    {
        let mutable i = f1
        i = function() -> integer {
            return 0
        }
        _ = i
    }
    {
        let (mutable i, f, s) = f3()
        i = 1
        (_, _, _) = (i, f, s)
    }
    {
        let (mutable i, mutable f, s) = f3()
        (i, f) = f2()
        (_, _, _) = (i, f, s)
    }
    {
        let (mutable i, mutable f, mutable s) = f3()
        (i, f, s) = f3()
        (_, _, _) = (i, f, s)
    }
}

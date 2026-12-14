// run
// Copyright 2015 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.
// Check that these do not use "by value" capturing,
// because changes are made to the value during the closure.

// X 0.0.1 — test/closure2.x
module main

let mutable never_val: boolean

function main() {
    {
        struct X {
            v: integer,
        }
        let mutable x = X {}
        function() {
            x.v += 1
        }()
        if x.v != 1 {
            panic("x.v != 1")
        }
        struct Y {
            export x: X,
        }
        let mutable y = Y {}
        function() {
            y.x.v = 1
        }()
        if y.x.v != 1 {
            panic("y.v != 1")
        }
    }
    {
        struct Z {
            a: [byte; 3],
        }
        let mutable z = Z {}
        function() {
            let mutable i = 0
            {
                z.a[1] = 1
                while i < 10 {
                    i += 1
                }
            }
        }()
        if z.a[1] != 1 {
            panic("z.a[1] != 1")
        }
    }
    {
        let mutable w = 0
        let mutable tmp = 0
        let f = function() {
            if w != 1 {
                panic("w != 1")
            }
        }
        function() {
            tmp = w
            _ = tmp
            function() {
                function() {
                    w += 1
                }()
            }()
        }()
        f()
    }
    {
        let mutable g: () -> integer = nil
        let mutable i: integer = 0
        for _range_k in 0..<([integer; 2])::zero().length() {
            i = _range_k
            if i == 0 {
                g = function() -> integer {
                    return i
                }
            }
        }
        if g() != 1 {
            panic("g() != 1")
        }
    }
    {
        let mutable g: () -> integer = nil
        let mutable q = 0
        for _ in 0..<([integer; 2])::zero().length() {
            q += 1
            g = function() -> integer {
                return q
            }
        }
        if g() != 2 {
            panic("g() != 2")
        }
    }
    {
        let mutable g: () -> integer = nil
        let mutable a: [integer; 2] = ([integer; 2])::zero()
        let mutable q = 0
        for _range_k in 0..<([integer; 2])::zero().length() {
            a[function() -> integer {
                q += 1
                return 0
            }()] = _range_k
            g = function() -> integer {
                return q
            }
        }
        if g() != 2 {
            panic("g() != 2")
        }
    }
    {
        let mutable g: () -> integer = nil
        let mutable q = 0
        (q, g) = (1, function() -> integer {
            return q
        })
        if never_val {
            g = function() -> integer {
                return 2
            }
        }
        if g() != 1 {
            panic("g() != 1")
        }
    }
}

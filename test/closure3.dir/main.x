// Copyright 2017 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.
// Check correctness of various closure corner cases
// that are expected to be inlined

// X 0.0.1 — test/closure3.dir/main.x
module main

let mutable ok: boolean

let mutable sink: integer

function main() {
    {
        {
            let x = function() -> integer {
                return 1
            }()
            if x != 1 {
                ppanic("x != 1")
            }
        }
        {
            let x = function() -> integer {
                return 1
            }
            if x() != 1 {
                _ = x
                ppanic("x() != 1")
            }
        }
    }
    {
        {
            let y = function(x: integer) -> integer {
                return x + 2
            }(40)
            if y != 42 {
                ppanic("y != 42")
            }
        }
        {
            let y = function(x: integer) -> integer {
                return x + 2
            }
            if y(40) != 42 {
                _ = y
                ppanic("y(40) != 42")
            }
        }
    }
    {
        let mutable y = function(x: integer) -> integer {
            return x + 2
        }
        y = function(x: integer) -> integer {
            return x + 1
        }
        if y(40) != 41 {
            ppanic("y(40) != 41")
        }
    }
    {
        function() {
            let mutable y = function(x: integer) -> integer {
                return x + 2
            }
            y = function(x: integer) -> integer {
                return x + 1
            }
            if y(40) != 41 {
                ppanic("y(40) != 41")
            }
        }()
    }
    {
        let mutable y = function(x: integer) -> integer {
            return x + 2
        }
        (y, sink) = (function(x: integer) -> integer {
            return x + 1
        }, 42)
        if y(40) != 41 {
            ppanic("y(40) != 41")
        }
    }
    {
        function() {
            let mutable y = function(x: integer) -> integer {
                return x + 2
            }
            (y, sink) = (function(x: integer) -> integer {
                return x + 1
            }, 42)
            if y(40) != 41 {
                ppanic("y(40) != 41")
            }
        }()
    }
    {
        let mutable y = function(x: integer) -> integer {
            return x + 2
        }
        (y, sink) = function() -> ((integer) -> integer, integer) {
            return (function(x: integer) -> integer {
                return x + 1
            }, 42)
        }()
        if y(40) != 41 {
            ppanic("y(40) != 41")
        }
    }
    {
        function() {
            let mutable y = function(x: integer) -> integer {
                return x + 2
            }
            (y, sink) = function() -> ((integer) -> integer, integer) {
                return (function(x: integer) -> integer {
                    return x + 1
                }, 42)
            }()
            if y(40) != 41 {
                ppanic("y(40) != 41")
            }
        }()
    }
    {
        let mutable y = function(x: integer) -> integer {
            return x + 2
        }
        (y, ok) = { 0: function(x: integer) -> integer {
            return x + 1
        } }[0]
        if y(40) != 41 {
            ppanic("y(40) != 41")
        }
    }
    {
        function() {
            let mutable y = function(x: integer) -> integer {
                return x + 2
            }
            (y, ok) = { 0: function(x: integer) -> integer {
                return x + 1
            } }[0]
            if y(40) != 41 {
                ppanic("y(40) != 41")
            }
        }()
    }
    {
        let mutable y = function(x: integer) -> integer {
            return x + 2
        }
        (y, ok) = try_as<(integer) -> integer>(function(x: integer) -> integer {
            return x + 1
        } as any)
        if y(40) != 41 {
            ppanic("y(40) != 41")
        }
    }
    {
        function() {
            let mutable y = function(x: integer) -> integer {
                return x + 2
            }
            (y, ok) = try_as<(integer) -> integer>(function(x: integer) -> integer {
                return x + 1
            } as any)
            if y(40) != 41 {
                ppanic("y(40) != 41")
            }
        }()
    }
    {
        let x = 42
        {
            let y = function() -> integer {
                return x
            }()
            if y != 42 {
                ppanic("y != 42")
            }
        }
        {
            let y = function() -> integer {
                return x
            }
            if y() != 42 {
                _ = y
                ppanic("y() != 42")
            }
        }
    }
    {
        let x = 42
        {
            let z = function(y: integer) -> integer {
                return function() -> integer {
                    return x + y
                }()
            }(1)
            if z != 43 {
                ppanic("z != 43")
            }
        }
        {
            let z = function(y: integer) -> integer {
                return function() -> integer {
                    return x + y
                }()
            }
            if z(1) != 43 {
                _ = z
                ppanic("z(1) != 43")
            }
        }
    }
    {
        let mutable a = 1
        function() {
            function() {
                a = 2
            }()
        }()
        if a != 2 {
            ppanic("a != 2")
        }
    }
    {
        let b = 2
        function(mutable b: integer) {
            function() {
                b = 3
            }()
            if b != 3 {
                ppanic("b != 3")
            }
        }(b)
        if b != 2 {
            ppanic("b != 2")
        }
    }
    {
        let mutable c = 3
        function() {
            c = 4
            function() {
                if c != 4 {
                    ppanic("c != 4")
                }
                recover()
            }()
        }()
        if c != 4 {
            ppanic("c != 4")
        }
    }
    {
        let a = 2
        {
            let r = function(x: integer) -> integer {
                let b = 3
                return function(y: integer) -> integer {
                    let c = 5
                    return function(z: integer) -> integer {
                        return a * x + b * y + c * z
                    }(10)
                }(100)
            }(1000)
            if r != 2350 {
                ppanic("r != 2350")
            }
        }
    }
    {
        let mutable a = 2
        {
            let r = function(x: integer) -> integer {
                let mutable b = 3
                return function(y: integer) -> integer {
                    let mutable c = 5
                    function(z: integer) {
                        a = a * x
                        b = b * y
                        c = c * z
                    }(10)
                    return a + c
                }(100) + b
            }(1000)
            if r != 2350 {
                ppanic("r != 2350")
            }
        }
        if a != 2000 {
            ppanic("a != 2000")
        }
    }
}

//x:noinline
function notmain() {
    {
        {
            let x = function() -> integer {
                return 1
            }()
            if x != 1 {
                ppanic("x != 1")
            }
        }
        {
            let x = function() -> integer {
                return 1
            }
            if x() != 1 {
                ppanic("x() != 1")
            }
        }
    }
}

//x:noinline
function ppanic(s: string) {
    panic(s)
}

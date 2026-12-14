// asmcheck
// Copyright 2019 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.
// These tests check code generation of switch statements.

// X 0.0.1 — test/codegen/switch.x
module codegen

// see issue 33934
function f(x: string) -> integer {
    when x is {
        "" => {
            return -1
        }
        "1" | "2" | "3" => {
            return -2
        }
        _ => {
            return -3
        }
    }
}

// use jump tables for 8+ string cases
// Using multiple return values prevent lookup tables.
function square_jump(x: integer) -> (integer, integer) {
    when x is {
        1 => {
            return (1, 1)
        }
        2 => {
            return (4, 2)
        }
        3 => {
            return (9, 3)
        }
        4 => {
            return (16, 4)
        }
        5 => {
            return (25, 5)
        }
        6 => {
            return (36, 6)
        }
        7 => {
            return (49, 7)
        }
        8 => {
            return (64, 8)
        }
        _ => {
            return (x * x, x)
        }
    }
}

// use lookup tables for 8+ int cases returning constants
function square_lookup(x: integer) -> integer {
    when x is {
        1 => {
            return 1
        }
        2 => {
            return 4
        }
        3 => {
            return 9
        }
        4 => {
            return 16
        }
        5 => {
            return 25
        }
        6 => {
            return 36
        }
        7 => {
            return 49
        }
        8 => {
            return 64
        }
        _ => {
            return x * x
        }
    }
}

// lookup tables work even when some cases use fallthrough,
// as long as enough non-fallthrough cases return constants.
function fallthrough_lookup(x: integer) -> integer {
    when x is {
        1 => {
            return 1
        }
        2 => {
            return 2
        }
        3 => {
            return 40
        }
        4 => {
            return 40
        }
        5 => {
            return 5
        }
        6 => {
            return 6
        }
        7 => {
            return 7
        }
        8 => {
            return 8
        }
        9 => {
            return x * x
        }
        _ => {
            return x * x
        }
    }
}

// use lookup tables for 8+ bool-returning cases
function bool_lookup(x: integer) -> boolean {
    when x is {
        1 => {
            return true
        }
        2 => {
            return false
        }
        3 => {
            return true
        }
        4 => {
            return false
        }
        5 => {
            return true
        }
        6 => {
            return false
        }
        7 => {
            return true
        }
        8 => {
            return false
        }
        _ => {
            return x > 0
        }
    }
}

// use lookup tables for 8+ float64-returning cases
function float_lookup(x: integer) -> float {
    when x is {
        1 => {
            return 1.5
        }
        2 => {
            return 2.5
        }
        3 => {
            return 3.5
        }
        4 => {
            return 4.5
        }
        5 => {
            return 5.5
        }
        6 => {
            return 6.5
        }
        7 => {
            return 7.5
        }
        8 => {
            return 8.5
        }
        _ => {
            return 0.0
        }
    }
}

// use lookup tables for 8+ string-returning cases
function string_lookup(x: integer) -> string {
    when x is {
        1 => {
            return "a"
        }
        2 => {
            return "b"
        }
        3 => {
            return "c"
        }
        4 => {
            return "d"
        }
        5 => {
            return "e"
        }
        6 => {
            return "f"
        }
        7 => {
            return "g"
        }
        8 => {
            return "h"
        }
        _ => {
            return ""
        }
    }
}

// use lookup tables for 8+ complex128-returning cases
function complex_lookup(x: integer) -> complex64 {
    when x is {
        1 => {
            return 1 + 2i
        }
        2 => {
            return 3 + 4i
        }
        3 => {
            return 5 + 6i
        }
        4 => {
            return 7 + 8i
        }
        5 => {
            return 9 + 10i
        }
        6 => {
            return 11 + 12i
        }
        7 => {
            return 13 + 14i
        }
        8 => {
            return 15 + 16i
        }
        _ => {
            return 0
        }
    }
}

// use jump tables for 8+ string lengths
function length(x: string) -> integer {
    when x is {
        "a" => {
            return 1
        }
        "bb" => {
            return 2
        }
        "ccc" => {
            return 3
        }
        "dddd" => {
            return 4
        }
        "eeeee" => {
            return 5
        }
        "ffffff" => {
            return 6
        }
        "ggggggg" => {
            return 7
        }
        "hhhhhhhh" => {
            return 8
        }
        _ => {
            return x.length()
        }
    }
}

// Use single-byte ordered comparisons for binary searching strings.
// See issue 53333.
function mimetype(ext: string) -> string {
    when ext is {
        ".htm" => {
            return "A"
        }
        ".eot" => {
            return "B"
        }
        ".svg" => {
            return "C"
        }
        ".ttf" => {
            return "D"
        }
        _ => {
            return ""
        }
    }
}

// use jump tables for type switches to concrete types.
function type_switch(x: any) -> integer {
    when x is {
        integer => {
            return 0
        }
        int8 => {
            return 1
        }
        int16 => {
            return 2
        }
        int32 => {
            return 3
        }
        int64 => {
            return 4
        }
    }
    return 7
}

export interface I {
    private function foo()
}

export interface J {
    private function bar()
}

export interface IJ extends I, J {}

export interface K {
    private function baz()
}

// use a runtime call for type switches to interface types.
function interface_switch(x: any) -> integer {
    when x is {
        I => {
            return 1
        }
        J => {
            return 2
        }
        _ => {
            return 3
        }
    }
}

function interface_switch2(x: K) -> integer {
    when x is {
        I => {
            return 1
        }
        J => {
            return 2
        }
        _ => {
            return 3
        }
    }
}

function interface_cast(x: any) -> integer {
    {
        let (_, ok) = try_as<I>(x)
        if ok {
            return 3
        }
    }
    return 5
}

function interface_cast2(x: K) -> integer {
    {
        let (_, ok) = try_as<I>(x)
        if ok {
            return 3
        }
    }
    return 5
}

function interface_conv(x: IJ) -> I {
    return x
}

// Make sure we can constant fold after inlining. See issue 71699.
function string_switch_inlineable(s: string) {
    when s is {
        "foo" | "bar" | "baz" | "goo" => {
        }
        _ => {
            println("no")
        }
    }
}

function string_switch() {
    string_switch_inlineable("foo")
}

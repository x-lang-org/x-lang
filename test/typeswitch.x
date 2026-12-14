// run
// Copyright 2009 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.
// Test simple type switches, including chans, maps etc.

// X 0.0.1 — test/typeswitch.x
module main

import os

export const BOOL = 0

export const INT = 1

export const FLOAT = 2

export const STRING = 3

export const STRUCT = 4

export const CHAN = 5

export const ARRAY = 6

export const MAP = 7

export const FUNC = 8

export const LAST = 9

export struct S {
    a: integer,
}

let s = S { a: 1234 }

let c = Channel<integer>::new()

let a = [0, 1, 2, 3]

let m = ({string: integer})::new()

function assert(b: boolean, s: string) {
    if not b {
        println(s)
        os::exit(1)
    }
}

function f(i: integer) -> any {
    when i is {
        BOOL => {
            return true
        }
        INT => {
            return 7
        }
        FLOAT => {
            return 7.4
        }
        STRING => {
            return "hello"
        }
        STRUCT => {
            return s
        }
        CHAN => {
            return c
        }
        ARRAY => {
            return a
        }
        MAP => {
            return m
        }
        FUNC => {
            return f
        }
    }
    panic("bad type number")
}

function main() {
    {
        let mutable i = BOOL
        while i < LAST {
            when f(i) is {
                boolean as x => {
                    assert(x == true and i == BOOL, "bool")
                }
                integer as x => {
                    assert(x == 7 and i == INT, "int")
                }
                float as x => {
                    assert(x == 7.4 and i == FLOAT, "float64")
                }
                string as x => {
                    assert(x == "hello" and i == STRING, "string")
                }
                S as x => {
                    assert(x.a == 1234 and i == STRUCT, "struct")
                }
                Channel<integer> as x => {
                    assert(x == c and i == CHAN, "chan")
                }
                [integer] as x => {
                    assert(x[3] == 3 and i == ARRAY, "array")
                }
                {string: integer} as x => {
                    assert(x != nil and i == MAP, "map")
                }
                (integer) -> any as x => {
                    assert(x != nil and i == FUNC, "fun")
                }
                _ => {
                    assert(false, "unknown")
                }
            }
            i += 1
        }
    }
    when {
        true => {
            assert(true, "switch 2 bool")
        }
        _ => {
            assert(false, "switch 2 unknown")
        }
    }
    when {
        true => {
            assert(true, "switch 3 bool")
        }
        _ => {
            assert(false, "switch 3 unknown")
        }
    }
    when false is {
        false => {
            assert(true, "switch 4 bool")
        }
        _ => {
            assert(false, "switch 4 unknown")
        }
    }
}

// run
// Copyright 2009 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.
// Test simple type switches on basic types.

// X 0.0.1 — test/typeswitch1.x
module main

import fmt

const A = 0

const B = 1

const C = 2

const D = 3

const E = 4

let x = [1, 2, 3]

function f(x: integer, mutable len: &byte) {
    *len = x as byte
}

function whatis(x: any) -> string {
    {
        let xx = x
        when xx is {
            _ => {
                return fmt::sprint("default ", xx)
            }
            integer | int8 | int16 | int32 as xx => {
                return fmt::sprint("signed ", xx)
            }
            int64 as xx => {
                return fmt::sprint("signed64 ", xx as int64)
            }
            uint | uint8 | uint16 | uint32 as xx => {
                return fmt::sprint("unsigned ", xx)
            }
            uint64 as xx => {
                return fmt::sprint("unsigned64 ", xx as uint64)
            }
            nil as xx => {
                return fmt::sprint("nil ", xx)
            }
        }
    }
    panic("not reached")
}

function whatis1(x: any) -> string {
    let xx = x
    when xx is {
        _ => {
            return fmt::sprint("default ", xx)
        }
        integer | int8 | int16 | int32 => {
            return fmt::sprint("signed ", xx)
        }
        int64 => {
            return fmt::sprint("signed64 ", assert_as<int64>(xx))
        }
        uint | uint8 | uint16 | uint32 => {
            return fmt::sprint("unsigned ", xx)
        }
        uint64 => {
            return fmt::sprint("unsigned64 ", assert_as<uint64>(xx))
        }
        nil => {
            return fmt::sprint("nil ", xx)
        }
    }
    panic("not reached")
}

function check(x: any, s: string) {
    let mutable w = whatis(x)
    if w != s {
        fmt::println("whatis", x, "=>", w, "!=", s)
        panic("fail")
    }
    w = whatis1(x)
    if w != s {
        fmt::println("whatis1", x, "=>", w, "!=", s)
        panic("fail")
    }
}

function main() {
    check(1, "signed 1")
    check(1 as uint, "unsigned 1")
    check(1 as int64, "signed64 1")
    check(1 as uint64, "unsigned64 1")
    check(1.5, "default 1.5")
    check(nil, "nil <nil>")
}

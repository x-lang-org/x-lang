// skip
// NOTE: the actual tests to run are rotate[0123].go
// Copyright 2012 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.
// Generate test of shift and rotate by constants.
// The output is compiled and run.
//
// The integer type depends on the value of mode (rotate direction,
// signedness).

// X 0.0.1 — test/rotate.x
module main

import bufio
import flag
import fmt
import os
import strings

function main() {
    flag::parse()
    let mutable b = bufio::new_writer(os::stdout)
    defer b.flush()
    fmt::fprintf(b, "%s\n", PROLOG)
    {
        let mutable log_bits = 3 as uint
        while log_bits <= 6 {
            let typ = fmt::sprintf("int%d", 1 << log_bits)
            fmt::fprint(b, strings::replace(CHECK_FUNC, "XXX", typ, -1))
            fmt::fprint(b, strings::replace(CHECK_FUNC, "XXX", "u" + typ, -1))
            gentest(b, 1 << log_bits, mode & 1 != 0, mode & 2 != 0)
            log_bits += 1
        }
    }
}

const PROLOG = "\n\npackage main\n\nimport (\n\t\"fmt\"\n\t\"os\"\n)\n\nvar (\n\ti8 int8 = 0x12\n\ti16 int16 = 0x1234\n\ti32 int32 = 0x12345678\n\ti64 int64 = 0x123456789abcdef0\n\tui8 uint8 = 0x12\n\tui16 uint16 = 0x1234\n\tui32 uint32 = 0x12345678\n\tui64 uint64 = 0x123456789abcdef0\n\n\tni8 = ^i8\n\tni16 = ^i16\n\tni32 = ^i32\n\tni64 = ^i64\n\tnui8 = ^ui8\n\tnui16 = ^ui16\n\tnui32 = ^ui32\n\tnui64 = ^ui64\n)\n\nvar nfail = 0\n\nfunc main() {\n\tif nfail > 0 {\n\t\tfmt.Printf(\"BUG\\n\")\n\t}\n}\n\n"

const CHECK_FUNC = "\nfunc check_XXX(desc string, have, want XXX) {\n\tif have != want {\n\t\tnfail++\n\t\tfmt.Printf(\"%s = %T(%#x), want %T(%#x)\\n\", desc, have, have, want, want)\n\t\tif nfail >= 100 {\n\t\t\tfmt.Printf(\"BUG: stopping after 100 failures\\n\")\n\t\t\tos.Exit(0)\n\t\t}\n\t}\n}\n"

let uop = ([(uint64, uint64) -> uint64; 2]) { function(x: uint64, y: uint64) -> uint64 {
    return x | y
}, function(x: uint64, y: uint64) -> uint64 {
    return x ^ y
} }

let iop = ([(int64, int64) -> int64; 2]) { function(x: int64, y: int64) -> int64 {
    return x | y
}, function(x: int64, y: int64) -> int64 {
    return x ^ y
} }

let cop = ([byte; 2]) { '|', '^' }

function gentest(b: &bufio::Writer, bits: uint, unsigned: boolean, inverted: boolean) {
    fmt::fprintf(b, "func init() {\n")
    defer fmt::fprintf(b, "}\n")
    let mutable n = 0
    {
        let mutable l = 0 as uint
        while l <= bits {
            {
                let mutable r = 0 as uint
                while r <= bits {
                    for (o, op) in cop {
                        let mutable typ = fmt::sprintf("int%d", bits)
                        let mutable v = fmt::sprintf("i%d", bits)
                        if unsigned {
                            typ = "u" + typ
                            v = "u" + v
                        }
                        let mutable v0 = 0x123456789abcdef0 as int64
                        if inverted {
                            v = "n" + v
                            v0 = ~v0
                        }
                        let expr1 = fmt::sprintf("%s<<%d %c %s>>%d", v, l, op, v, r)
                        let expr2 = fmt::sprintf("%s>>%d %c %s<<%d", v, r, op, v, l)
                        let mutable result: string = ""
                        if unsigned {
                            let mutable v = (v0 as uint64) >> (64 - bits)
                            v = uop[o](v << l, v >> r)
                            v <<= 64 - bits
                            v >>= 64 - bits
                            result = fmt::sprintf("%#x", v)
                        } else {
                            let mutable v = (v0 as int64) >> (64 - bits)
                            v = iop[o](v << l, v >> r)
                            v <<= 64 - bits
                            v >>= 64 - bits
                            result = fmt::sprintf("%#x", v)
                        }
                        fmt::fprintf(b, "\tcheck_%s(%q, %s, %s(%s))\n", typ, expr1, expr1, typ, result)
                        fmt::fprintf(b, "\tcheck_%s(%q, %s, %s(%s))\n", typ, expr2, expr2, typ, result)
                        {
                            n += 1
                            if n >= 50 {
                                fmt::fprintf(b, "}\n")
                                fmt::fprintf(b, "func init() {\n")
                                n = 0
                            }
                        }
                    }
                    r += 1
                }
            }
            l += 1
        }
    }
}

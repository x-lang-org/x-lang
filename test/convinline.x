// runoutput
//x:build !wasm
// Copyright 2022 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// X 0.0.1 — test/convinline.x
module main

import bytes
import fmt
import math
import math.bits
import os
import strconv
import strings

let types = [
    "int", "int8", "int16", "int32", "int64", "uint", "uint8", "uint16", "uint32", "uint64",
    "uintptr", "float32", "float64"
]

function main() {
    let mutable prog = bytes::Buffer {}
    fmt::fprintf(&prog, "package main\n\n")
    fmt::fprintf(&prog, "import ( \"fmt\"; \"math\" )\n")
    for t1 in types {
        for t2 in types {
            fmt::fprintf(&prog, "func %[1]s_to_%[2]s(x %[1]s) %[2]s { return %[2]s(x) }\n", t1, t2)
        }
    }
    let mutable outputs: [string] = nil
    let mutable exprs: [string] = nil
    fmt::fprintf(&prog, "var (\n")
    for t1 in types {
        let mutable inputs: [string] = nil
        when t1 is {
            "int64" | "int" => {
                if t1 == "int64" or bits::UINT_SIZE == 64 {
                    inputs = inputs.appending_all([
                        "-0x8000_0000_0000_0000", "-0x7fff_ffff_ffff_ffff", "-0x12_3456_7890", "0x12_3456_7890",
                        "0x7fff_ffff_ffff_ffff"
                    ])
                }
                {
                    inputs = inputs.appending_all(["-0x8000_0000", "-0x7fff_ffff", "-0x12_3456", "0x12_3456", "0x7fff_ffff"])
                }
                {
                    inputs = inputs.appending_all(["-0x8000", "-0x7fff", "-0x1234", "0x1234", "0x7fff"])
                }
                {
                    inputs = inputs.appending_all(["-0x80", "-0x7f", "-0x12", "-1", "0", "1", "0x12", "0x7f"])
                }
            }
            "int32" => {
                inputs = inputs.appending_all(["-0x8000_0000", "-0x7fff_ffff", "-0x12_3456", "0x12_3456", "0x7fff_ffff"])
                {
                    inputs = inputs.appending_all(["-0x8000", "-0x7fff", "-0x1234", "0x1234", "0x7fff"])
                }
                {
                    inputs = inputs.appending_all(["-0x80", "-0x7f", "-0x12", "-1", "0", "1", "0x12", "0x7f"])
                }
            }
            "int16" => {
                inputs = inputs.appending_all(["-0x8000", "-0x7fff", "-0x1234", "0x1234", "0x7fff"])
                {
                    inputs = inputs.appending_all(["-0x80", "-0x7f", "-0x12", "-1", "0", "1", "0x12", "0x7f"])
                }
            }
            "int8" => {
                inputs = inputs.appending_all(["-0x80", "-0x7f", "-0x12", "-1", "0", "1", "0x12", "0x7f"])
            }
            "uint64" | "uint" | "uintptr" => {
                if t1 == "uint64" or bits::UINT_SIZE == 64 {
                    inputs = inputs.appending_all(["0x12_3456_7890", "0x7fff_ffff_ffff_ffff", "0x8000_0000_0000_0000", "0xffff_ffff_ffff_ffff"])
                }
                {
                    inputs = inputs.appending_all(["0x12_3456", "0x7fff_ffff", "0x8000_0000", "0xffff_ffff"])
                }
                {
                    inputs = inputs.appending_all(["0x1234", "0x7fff", "0x8000", "0xffff"])
                }
                {
                    inputs = inputs.appending_all(["0", "1", "0x12", "0x7f", "0x80", "0xff"])
                }
            }
            "uint32" => {
                inputs = inputs.appending_all(["0x12_3456", "0x7fff_ffff", "0x8000_0000", "0xffff_ffff"])
                {
                    inputs = inputs.appending_all(["0x1234", "0x7fff", "0x8000", "0xffff"])
                }
                {
                    inputs = inputs.appending_all(["0", "1", "0x12", "0x7f", "0x80", "0xff"])
                }
            }
            "uint16" => {
                inputs = inputs.appending_all(["0x1234", "0x7fff", "0x8000", "0xffff"])
                {
                    inputs = inputs.appending_all(["0", "1", "0x12", "0x7f", "0x80", "0xff"])
                }
            }
            "uint8" => {
                inputs = inputs.appending_all(["0", "1", "0x12", "0x7f", "0x80", "0xff"])
            }
            "float64" => {
                inputs = inputs.appending_all([
                    "-1.79769313486231570814527423731704356798070e+308", "-1e300", "-1e100", "-1e40",
                    "-3.5e38", "3.5e38", "1e40", "1e100", "1e300",
                    "1.79769313486231570814527423731704356798070e+308"
                ])
                {
                    inputs = inputs.appending_all([
                        "-3.40282346638528859811704183484516925440e+38", "-1e38", "-1.5",
                        "-1.401298464324817070923729583289916131280e-45", "0",
                        "1.401298464324817070923729583289916131280e-45", "1.5", "1e38",
                        "3.40282346638528859811704183484516925440e+38"
                    ])
                }
            }
            "float32" => {
                inputs = inputs.appending_all([
                    "-3.40282346638528859811704183484516925440e+38", "-1e38", "-1.5",
                    "-1.401298464324817070923729583289916131280e-45", "0",
                    "1.401298464324817070923729583289916131280e-45", "1.5", "1e38",
                    "3.40282346638528859811704183484516925440e+38"
                ])
            }
        }
        for t2 in types {
            for x in inputs {
                let code = fmt::sprintf("%s_to_%s(%s)", t1, t2, x)
                fmt::fprintf(&prog, "\tv%d = %s\n", outputs.length(), code)
                exprs = exprs.appending(code)
                outputs = outputs.appending(convert(x, t1, t2))
            }
        }
    }
    fmt::fprintf(&prog, ")\n\n")
    fmt::fprintf(&prog, "func main() {\n\tok := true\n")
    for (i, out) in outputs {
        fmt::fprintf(&prog, "\tif v%d != %s { fmt.Println(%q, \"=\", v%d, \"want\", %s); ok = false }\n", i, out, exprs[i], i, out)
    }
    fmt::fprintf(&prog, "\tif !ok { println(\"FAIL\") }\n")
    fmt::fprintf(&prog, "}\n")
    os::stdout.write(prog.bytes())
}

function convert(x: string, t1: string, t2: string) -> string {
    if strings::has_prefix(t1, "int") {
        let (v, err) = strconv::parse_int(x, 0, 64)
        if err != nil {
            println(x, t1, t2)
            panic(err)
        }
        return convert1(v, t2)
    }
    if strings::has_prefix(t1, "uint") {
        let (v, err) = strconv::parse_uint(x, 0, 64)
        if err != nil {
            println(x, t1, t2)
            panic(err)
        }
        return convert1(v, t2)
    }
    if strings::has_prefix(t1, "float") {
        let (mutable v, err) = strconv::parse_float(x, 64)
        if err != nil {
            println(x, t1, t2)
            panic(err)
        }
        if t1 == "float32" {
            v = v as float32 as float
        }
        return convert1(v, t2)
    }
    panic(t1)
}

function convert1<T: int64 | uint64 | float>(v: T, t2: string) -> string {
    when t2 is {
        "int" => {
            return fmt::sprintf("%s(%#x)", t2, v as integer)
        }
        "int8" => {
            return fmt::sprintf("%s(%#x)", t2, v as int8)
        }
        "int16" => {
            return fmt::sprintf("%s(%#x)", t2, v as int16)
        }
        "int32" => {
            return fmt::sprintf("%s(%#x)", t2, v as int32)
        }
        "int64" => {
            return fmt::sprintf("%s(%#x)", t2, v as int64)
        }
        "uint" => {
            return fmt::sprintf("%s(%#x)", t2, v as uint)
        }
        "uint8" => {
            return fmt::sprintf("%s(%#x)", t2, v as uint8)
        }
        "uint16" => {
            return fmt::sprintf("%s(%#x)", t2, v as uint16)
        }
        "uint32" => {
            return fmt::sprintf("%s(%#x)", t2, v as uint32)
        }
        "uint64" => {
            return fmt::sprintf("%s(%#x)", t2, v as uint64)
        }
        "uintptr" => {
            return fmt::sprintf("%s(%#x)", t2, v as uintptr)
        }
        "float32" => {
            let v = v as float32
            if math::is_inf(v as float, -1) {
                return "float32(math.Inf(-1))"
            }
            if math::is_inf(v as float, +1) {
                return "float32(math.Inf(+1))"
            }
            return fmt::sprintf("%s(%v)", t2, v as float)
        }
        "float64" => {
            return fmt::sprintf("%s(%v)", t2, v as float)
        }
    }
    panic(t2)
}

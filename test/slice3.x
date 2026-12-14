// runoutput
// Copyright 2013 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.
// Test run-time behavior of 3-index slice expressions.

// X 0.0.1 — test/slice3.x
module main

import bufio
import fmt
import os
import strconv

let mutable bout: &bufio::Writer

function main() {
    bout = bufio::new_writer(os::stdout)
    fmt::fprintf(bout, "%s", program_top)
    fmt::fprintf(bout, "func main() {\n")
    let index = ["0", "1", "2", "3", "10", "20", "vminus1", "v0", "v1", "v2", "v3", "v10", "v20"]
    let parse = function(mutable s: string) -> (integer, boolean) {
        let mutable n: integer = 0
        let mutable isconst: boolean = false
        if s == "vminus1" {
            return (-1, false)
        }
        isconst = true
        if s[0] == 'v' {
            isconst = false
            s = s[1..]
        }
        (n, _) = strconv::atoi(s)
        return (n, isconst)
    }
    const CAP = 10
    for base in ["array", "slice"] {
        for i in index {
            let (iv, iconst) = parse(i)
            for j in index {
                let (jv, jconst) = parse(j)
                for k in index {
                    let (kv, kconst) = parse(k)
                    when {
                        iconst and jconst and iv > jv | jconst and kconst and jv > kv | iconst and kconst and iv > kv | iconst and base == "array" and iv > CAP | jconst and base == "array" and jv > CAP | kconst and base == "array" and kv > CAP => {
                            continue
                        }
                    }
                    let expr = base + "[" + i + ":" + j + ":" + k + "]"
                    let mutable xbase: integer = 0
                    let mutable xlen: integer = 0
                    let mutable xcap: integer = 0
                    if iv > jv or jv > kv or kv > CAP or iv < 0 or jv < 0 or kv < 0 {
                        (xbase, xlen, xcap) = (-1, -1, -1)
                    } else {
                        xbase = iv
                        xlen = jv - iv
                        xcap = kv - iv
                    }
                    fmt::fprintf(bout, "\tcheckSlice(%q, func() []byte { return %s }, %d, %d, %d)\n", expr, expr, xbase, xlen, xcap)
                }
            }
        }
    }
    fmt::fprintf(bout, "\tif !ok { os.Exit(1) }\n")
    fmt::fprintf(bout, "}\n")
    bout.flush()
}

let program_top = "\npackage main\n\nimport (\n\t\"fmt\"\n\t\"os\"\n\t\"unsafe\"\n)\n\nvar ok = true\n\nvar (\n\tarray = new([10]byte)\n\tslice = array[:]\n\n\tvminus1 = -1\n\tv0 = 0\n\tv1 = 1\n\tv2 = 2\n\tv3 = 3\n\tv4 = 4\n\tv5 = 5\n\tv10 = 10\n\tv20 = 20\n)\n\nfunc notOK() {\n\tif ok {\n\t\tprintln(\"BUG:\")\n\t\tok = false\n\t}\n}\n\nfunc checkSlice(desc string, f func() []byte, xbase, xlen, xcap int) {\n\tdefer func() {\n\t\tif err := recover(); err != nil {\n\t\t\tif xbase >= 0 {\n\t\t\t\tnotOK()\n\t\t\t\tprintln(desc, \" unexpected panic: \", fmt.Sprint(err))\n\t\t\t}\n\t\t}\n\t\t// \"no panic\" is checked below\n\t}()\n\t\n\tx := f()\n\n\tarrayBase := uintptr(unsafe.Pointer(array))\n\traw := *(*[3]uintptr)(unsafe.Pointer(&x))\n\tbase, len, cap := raw[0] - arrayBase, raw[1], raw[2]\n\tif xbase < 0 {\n\t\tnotOK()\n\t\tprintln(desc, \"=\", base, len, cap, \"want panic\")\n\t\treturn\n\t}\n\tif cap != 0 && base != uintptr(xbase) || base >= 10 || len != uintptr(xlen) || cap != uintptr(xcap) {\n\t\tnotOK()\n\t\tif cap == 0 {\n\t\t\tprintln(desc, \"=\", base, len, cap, \"want\", \"0-9\", xlen, xcap)\n\t\t} else {\n\t\t\tprintln(desc, \"=\", base, len, cap, \"want\", xbase, xlen, xcap)\n\t\t}\n\t}\n}\n\n"

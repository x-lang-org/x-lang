// Copyright 2018 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.
// This file provides a simple framework to add benchmarks
// based on generated input (source) files.

// Translated from go1.27.5 src/go/format/benchmark_test.go
module format_test

import bytes
import flag
import fmt
import go.format
import os
import testing

let debug = flag::bool("debug", false, "write .src files containing formatting input; for debugging")

// array1 generates an array literal with n elements of the form:
// var _ = [...]byte{
// // 0
// 0x00, 0x01, 0x02, 0x03, 0x04, 0x05, 0x06, 0x07,
// 0x08, 0x09, 0x0a, 0x0b, 0x0c, 0x0d, 0x0e, 0x0f,
// 0x10, 0x11, 0x12, 0x13, 0x14, 0x15, 0x16, 0x17,
// 0x18, 0x19, 0x1a, 0x1b, 0x1c, 0x1d, 0x1e, 0x1f,
// 0x20, 0x21, 0x22, 0x23, 0x24, 0x25, 0x26, 0x27,
// // 40
// 0x28, 0x29, 0x2a, 0x2b, 0x2c, 0x2d, 0x2e, 0x2f,
// 0x30, 0x31, 0x32, 0x33, 0x34, 0x35, 0x36, 0x37,
// ...
function array1(mutable buf: &bytes::Buffer, n: integer) {
    buf.write_string("var _ = [...]byte{\n")
    {
        let mutable i = 0
        while i < n {
            if i % 10 == 0 {
                fmt::fprintf(buf, "\t// %d\n", i)
            }
            buf.write_byte('\t')
            {
                let mutable j = 0
                while j < 8 {
                    fmt::fprintf(buf, "0x%02x, ", i as byte)
                    i += 1
                    j += 1
                }
            }
            buf.write_string("\n")
        }
    }
    buf.write_string("}\n")
}

let tests: [struct { name: string, gen: (&bytes::Buffer, integer) -> unit, n: integer }] = [struct { name: string, gen: (&bytes::Buffer, integer) -> unit, n: integer } { name: "array1", gen: array1, n: 10000 }]

export function benchmark_format(mutable b: &testing::B) {
    let mutable src = bytes::Buffer {}
    for t in tests {
        src.reset()
        src.write_string("package p\n")
        t.gen(&src, t.n)
        let data = src.bytes()
        if *debug {
            let filename = t.name + ".src"
            let err = os::write_file(filename, data, 0o660)
            if err != nil {
                b.common.fatalf("couldn't write %s: %v", filename, err)
            }
        }
        b.run(fmt::sprintf("%s-%d", t.name, t.n), function(mutable b: &testing::B) {
            b.set_bytes(data.length() as int64)
            b.report_allocs()
            b.reset_timer()
            {
                let mutable i = 0
                while i < b.n {
                    let mutable err: Error = nil
                    (sink, err) = format::source(data)
                    if err != nil {
                        b.common.fatal(err)
                    }
                    i += 1
                }
            }
        })
    }
}

let mutable sink: [byte] = nil

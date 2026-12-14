// Copyright 2012 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// Translated from go1.27.5 src/compress/flate/reader_test.go
module flate

import bytes
import io
import os
import runtime
import strings
import testing

export function test_nlit_out_of_range(t: &testing::T) {
    io::copy(io::discard, new_reader(strings::new_reader("\xfc\xfe\x36\xe7\x5e\x1c\xef\xb3\x55\x58\x77\xb6\x56\xb5\x43\xf4" + "\x6f\xf2\xd2\xe6\x3d\x99\xa0\x85\x8c\x48\xeb\xf8\xda\x83\x04\x2a" + "\x75\xc4\xf8\x0f\x12\x11\xb9\xb4\x4b\x09\xa0\xbe\x8b\x91\x4c")))
}

let suites: [struct { name: string, file: string }] = [struct { name: string, file: string } { name: "Digits", file: "../testdata/e.txt" }, struct { name: string, file: string } { name: "Newton", file: "../../testdata/Isaac.Newton-Opticks.txt" }]

export function benchmark_decode(b: &testing::B) {
    do_bench(b, function(mutable b: &testing::B, mutable buf0: [byte], level: integer, n: integer) {
        b.report_allocs()
        b.stop_timer()
        b.set_bytes(n as int64)
        let mutable compressed = &bytes::Buffer {}
        let (mutable w, err) = new_writer(compressed, level)
        if err != nil {
            b.common.fatal(err)
        }
        {
            let mutable i = 0
            while i < n {
                if buf0.length() > n - i {
                    buf0 = buf0[..<n - i]
                }
                io::copy(w, bytes::new_reader(buf0))
                i += buf0.length()
            }
        }
        w.close()
        let buf1 = compressed.bytes()
        (buf0, compressed, w) = (nil, nil, nil)
        runtime::gc()
        b.start_timer()
        {
            let mutable i = 0
            while i < b.n {
                io::copy(io::discard, new_reader(bytes::new_reader(buf1)))
                i += 1
            }
        }
    })
}

let level_tests: [struct { name: string, level: integer }] = [struct { name: string, level: integer } { name: "Huffman", level: HUFFMAN_ONLY }, struct { name: string, level: integer } { name: "Speed", level: BEST_SPEED }, struct { name: string, level: integer } { name: "Default", level: DEFAULT_COMPRESSION }, struct { name: string, level: integer } { name: "Compression", level: BEST_COMPRESSION }]

let sizes: [struct { name: string, n: integer }] = [struct { name: string, n: integer } { name: "1e4", n: 1e4 }, struct { name: string, n: integer } { name: "1e5", n: 1e5 }, struct { name: string, n: integer } { name: "1e6", n: 1e6 }]

function do_bench(mutable b: &testing::B, f: (&testing::B, [byte], integer, integer) -> unit) {
    for suite in suites {
        let (buf, err) = os::read_file(suite.file)
        if err != nil {
            b.common.fatal(err)
        }
        if buf.length() == 0 {
            b.common.fatalf("test file %q has no data", suite.file)
        }
        for l in level_tests {
            for s in sizes {
                b.run(suite.name + "/" + l.name + "/" + s.name, function(b: &testing::B) {
                    f(b, buf, l.level, s.n)
                })
            }
        }
    }
}

// Copyright 2020 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// Translated from go1.27.5 src/cmd/compile/internal/test/mulconst_test.go
module test

import bytes
import fmt
import internal.testenv
import os
import path.filepath
import strings
import testing

export function test_constant_multiplies(mutable t: &testing::T) {
    testenv::must_have_go_run(t)
    let signs = ["", "u"]
    let widths = [8, 16, 32, 64]
    let mutable code = bytes::Buffer {}
    fmt::fprintf(&code, "package main\n")
    for b in widths {
        for s in signs {
            fmt::fprintf(&code, "type test_%s%d struct {\n", s, b)
            fmt::fprintf(&code, "    m %sint%d\n", s, b)
            fmt::fprintf(&code, "    f func(%sint%d)%sint%d\n", s, b, s, b)
            fmt::fprintf(&code, "}\n")
            fmt::fprintf(&code, "var test_%s%ds []test_%s%d\n", s, b, s, b)
        }
    }
    for b in widths {
        for s in signs {
            let mutable lo = -256
            let mutable hi = 256
            if b == 8 {
                lo = -128
                hi = 127
            }
            if s == "u" {
                lo = 0
            }
            {
                let mutable i = lo
                while i <= hi {
                    let mutable name = fmt::sprintf("f_%s%d_%d", s, b, i)
                    name = strings::replace_all(name, "-", "n")
                    fmt::fprintf(&code, "func %s(x %sint%d) %sint%d {\n", name, s, b, s, b)
                    fmt::fprintf(&code, "    return x*%d\n", i)
                    fmt::fprintf(&code, "}\n")
                    fmt::fprintf(&code, "func init() {\n")
                    fmt::fprintf(&code, "    test_%s%ds = append(test_%s%ds, test_%s%d{%d, %s})\n", s, b, s, b, s, b, i, name)
                    fmt::fprintf(&code, "}\n")
                    i += 1
                }
            }
        }
    }
    fmt::fprintf(&code, "func main() {\n")
    for b in widths {
        for s in signs {
            let mutable lo = -256
            let hi = 256
            if s == "u" {
                lo = 0
            }
            fmt::fprintf(&code, "    for _, tst := range test_%s%ds {\n", s, b)
            fmt::fprintf(&code, "        for x := %d; x <= %d; x++ {\n", lo, hi)
            fmt::fprintf(&code, "            y := %sint%d(x)\n", s, b)
            fmt::fprintf(&code, "            if tst.f(y) != y*tst.m {\n")
            fmt::fprintf(&code, "                panic(tst.m)\n")
            fmt::fprintf(&code, "            }\n")
            fmt::fprintf(&code, "        }\n")
            fmt::fprintf(&code, "    }\n")
        }
    }
    fmt::fprintf(&code, "}\n")
    fmt::printf("CODE:\n%s\n", code.bytes() as string)
    let tmpdir = t.common.temp_dir()
    let src = filepath::join(tmpdir, "x.go")
    let mutable err = os::write_file(src, code.bytes(), 0o644)
    if err != nil {
        t.common.fatalf("write file failed: %v", err)
    }
    let mutable cmd = testenv::command(t, testenv::go_tool_path(t), "run", src)
    let mutable out: [byte] = nil
    (out, err) = cmd.combined_output()
    if err != nil {
        t.common.fatalf("go run failed: %v\n%s", err, out)
    }
    if out.length() > 0 {
        t.common.fatalf("got output when expecting none: %s\n", out as string)
    }
}

let mutable mul_sink_i32: int32 = 0

let mutable mul_sink_i64: int64 = 0

let mutable mul_sink_u32: uint32 = 0

let mutable mul_sink_u64: uint64 = 0

export function benchmark_mulconst_i32(mutable b: &testing::B) {
    b.run("3", function(b: &testing::B) {
        let mutable x = 1 as int32
        {
            let mutable i = 0
            while i < b.n {
                x *= 3
                i += 1
            }
        }
        mul_sink_i32 = x
    })
    b.run("5", function(b: &testing::B) {
        let mutable x = 1 as int32
        {
            let mutable i = 0
            while i < b.n {
                x *= 5
                i += 1
            }
        }
        mul_sink_i32 = x
    })
    b.run("12", function(b: &testing::B) {
        let mutable x = 1 as int32
        {
            let mutable i = 0
            while i < b.n {
                x *= 12
                i += 1
            }
        }
        mul_sink_i32 = x
    })
    b.run("120", function(b: &testing::B) {
        let mutable x = 1 as int32
        {
            let mutable i = 0
            while i < b.n {
                x *= 120
                i += 1
            }
        }
        mul_sink_i32 = x
    })
    b.run("-120", function(b: &testing::B) {
        let mutable x = 1 as int32
        {
            let mutable i = 0
            while i < b.n {
                x *= -120
                i += 1
            }
        }
        mul_sink_i32 = x
    })
    b.run("65537", function(b: &testing::B) {
        let mutable x = 1 as int32
        {
            let mutable i = 0
            while i < b.n {
                x *= 65537
                i += 1
            }
        }
        mul_sink_i32 = x
    })
    b.run("65538", function(b: &testing::B) {
        let mutable x = 1 as int32
        {
            let mutable i = 0
            while i < b.n {
                x *= 65538
                i += 1
            }
        }
        mul_sink_i32 = x
    })
}

export function benchmark_mulconst_i64(mutable b: &testing::B) {
    b.run("3", function(b: &testing::B) {
        let mutable x = 1 as int64
        {
            let mutable i = 0
            while i < b.n {
                x *= 3
                i += 1
            }
        }
        mul_sink_i64 = x
    })
    b.run("5", function(b: &testing::B) {
        let mutable x = 1 as int64
        {
            let mutable i = 0
            while i < b.n {
                x *= 5
                i += 1
            }
        }
        mul_sink_i64 = x
    })
    b.run("12", function(b: &testing::B) {
        let mutable x = 1 as int64
        {
            let mutable i = 0
            while i < b.n {
                x *= 12
                i += 1
            }
        }
        mul_sink_i64 = x
    })
    b.run("120", function(b: &testing::B) {
        let mutable x = 1 as int64
        {
            let mutable i = 0
            while i < b.n {
                x *= 120
                i += 1
            }
        }
        mul_sink_i64 = x
    })
    b.run("-120", function(b: &testing::B) {
        let mutable x = 1 as int64
        {
            let mutable i = 0
            while i < b.n {
                x *= -120
                i += 1
            }
        }
        mul_sink_i64 = x
    })
    b.run("65537", function(b: &testing::B) {
        let mutable x = 1 as int64
        {
            let mutable i = 0
            while i < b.n {
                x *= 65537
                i += 1
            }
        }
        mul_sink_i64 = x
    })
    b.run("65538", function(b: &testing::B) {
        let mutable x = 1 as int64
        {
            let mutable i = 0
            while i < b.n {
                x *= 65538
                i += 1
            }
        }
        mul_sink_i64 = x
    })
}

export function benchmark_mulconst_u32(mutable b: &testing::B) {
    b.run("3", function(b: &testing::B) {
        let mutable x = 1 as uint32
        {
            let mutable i = 0
            while i < b.n {
                x *= 3
                i += 1
            }
        }
        mul_sink_u32 = x
    })
    b.run("5", function(b: &testing::B) {
        let mutable x = 1 as uint32
        {
            let mutable i = 0
            while i < b.n {
                x *= 5
                i += 1
            }
        }
        mul_sink_u32 = x
    })
    b.run("12", function(b: &testing::B) {
        let mutable x = 1 as uint32
        {
            let mutable i = 0
            while i < b.n {
                x *= 12
                i += 1
            }
        }
        mul_sink_u32 = x
    })
    b.run("120", function(b: &testing::B) {
        let mutable x = 1 as uint32
        {
            let mutable i = 0
            while i < b.n {
                x *= 120
                i += 1
            }
        }
        mul_sink_u32 = x
    })
    b.run("65537", function(b: &testing::B) {
        let mutable x = 1 as uint32
        {
            let mutable i = 0
            while i < b.n {
                x *= 65537
                i += 1
            }
        }
        mul_sink_u32 = x
    })
    b.run("65538", function(b: &testing::B) {
        let mutable x = 1 as uint32
        {
            let mutable i = 0
            while i < b.n {
                x *= 65538
                i += 1
            }
        }
        mul_sink_u32 = x
    })
}

export function benchmark_mulconst_u64(mutable b: &testing::B) {
    b.run("3", function(b: &testing::B) {
        let mutable x = 1 as uint64
        {
            let mutable i = 0
            while i < b.n {
                x *= 3
                i += 1
            }
        }
        mul_sink_u64 = x
    })
    b.run("5", function(b: &testing::B) {
        let mutable x = 1 as uint64
        {
            let mutable i = 0
            while i < b.n {
                x *= 5
                i += 1
            }
        }
        mul_sink_u64 = x
    })
    b.run("12", function(b: &testing::B) {
        let mutable x = 1 as uint64
        {
            let mutable i = 0
            while i < b.n {
                x *= 12
                i += 1
            }
        }
        mul_sink_u64 = x
    })
    b.run("120", function(b: &testing::B) {
        let mutable x = 1 as uint64
        {
            let mutable i = 0
            while i < b.n {
                x *= 120
                i += 1
            }
        }
        mul_sink_u64 = x
    })
    b.run("65537", function(b: &testing::B) {
        let mutable x = 1 as uint64
        {
            let mutable i = 0
            while i < b.n {
                x *= 65537
                i += 1
            }
        }
        mul_sink_u64 = x
    })
    b.run("65538", function(b: &testing::B) {
        let mutable x = 1 as uint64
        {
            let mutable i = 0
            while i < b.n {
                x *= 65538
                i += 1
            }
        }
        mul_sink_u64 = x
    })
}

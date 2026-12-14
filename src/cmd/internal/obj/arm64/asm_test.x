// Copyright 2016 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// Translated from go1.27.5 src/cmd/internal/obj/arm64/asm_test.go
module arm64

import bytes
import fmt
import internal.testenv
import os
import path.filepath
import regexp
import testing
import unsafe as _

//go:linkname run_assembler cmd/internal/obj/arm64.runAssembler
function run_assembler(mutable t: &testing::T, srcdata: string) -> [byte] {
    let dir = t.temp_dir()
    defer os::remove_all(dir)
    let srcfile = filepath::join(dir, "testdata.s")
    let outfile = filepath::join(dir, "testdata.o")
    os::write_file(srcfile, srcdata as [byte], 0o644)
    let mutable cmd = testenv::command(t, testenv::go_tool_path(t), "tool", "asm", "-S", "-o", outfile, srcfile)
    cmd.env = os::environ().appending_all(["GOOS=linux", "GOARCH=arm64"])
    let (out, err) = cmd.combined_output()
    if err != nil {
        t.errorf("The build failed: %v, output:\n%s", err, out)
    }
    return out
}

//go:linkname test_split_imm24u_scaled cmd/internal/obj/arm64.TestSplitImm24uScaled
export function test_split_imm24u_scaled(mutable t: &testing::T) {
    let tests: [struct { v: int32, shift: integer, want_err: boolean, want_hi: int32, want_lo: int32 }] = [struct { v: int32, shift: integer, want_err: boolean, want_hi: int32, want_lo: int32 } {
        v: 0,
        shift: 0,
        want_hi: 0,
        want_lo: 0,
    }, struct { v: int32, shift: integer, want_err: boolean, want_hi: int32, want_lo: int32 } {
        v: 0x1001,
        shift: 0,
        want_hi: 0x2,
        want_lo: 0xfff,
    }, struct { v: int32, shift: integer, want_err: boolean, want_hi: int32, want_lo: int32 } {
        v: 0xffffff,
        shift: 0,
        want_hi: 0xfff000,
        want_lo: 0xfff,
    }, struct { v: int32, shift: integer, want_err: boolean, want_hi: int32, want_lo: int32 } { v: 0xffffff, shift: 1, want_err: true }, struct { v: int32, shift: integer, want_err: boolean, want_hi: int32, want_lo: int32 } {
        v: 0xfe,
        shift: 1,
        want_hi: 0x0,
        want_lo: 0x7f,
    }, struct { v: int32, shift: integer, want_err: boolean, want_hi: int32, want_lo: int32 } {
        v: 0x10fe,
        shift: 1,
        want_hi: 0x0,
        want_lo: 0x87f,
    }, struct { v: int32, shift: integer, want_err: boolean, want_hi: int32, want_lo: int32 } {
        v: 0x2002,
        shift: 1,
        want_hi: 0x4,
        want_lo: 0xfff,
    }, struct { v: int32, shift: integer, want_err: boolean, want_hi: int32, want_lo: int32 } {
        v: 0xfffffe,
        shift: 1,
        want_hi: 0xffe000,
        want_lo: 0xfff,
    }, struct { v: int32, shift: integer, want_err: boolean, want_hi: int32, want_lo: int32 } {
        v: 0x1000ffe,
        shift: 1,
        want_hi: 0xfff000,
        want_lo: 0xfff,
    }, struct { v: int32, shift: integer, want_err: boolean, want_hi: int32, want_lo: int32 } { v: 0x1001000, shift: 1, want_err: true }, struct { v: int32, shift: integer, want_err: boolean, want_hi: int32, want_lo: int32 } { v: 0x1000001, shift: 1, want_err: true }, struct { v: int32, shift: integer, want_err: boolean, want_hi: int32, want_lo: int32 } { v: 0xfffffe, shift: 2, want_err: true }, struct { v: int32, shift: integer, want_err: boolean, want_hi: int32, want_lo: int32 } {
        v: 0x4004,
        shift: 2,
        want_hi: 0x8,
        want_lo: 0xfff,
    }, struct { v: int32, shift: integer, want_err: boolean, want_hi: int32, want_lo: int32 } {
        v: 0xfffffc,
        shift: 2,
        want_hi: 0xffc000,
        want_lo: 0xfff,
    }, struct { v: int32, shift: integer, want_err: boolean, want_hi: int32, want_lo: int32 } {
        v: 0x1002ffc,
        shift: 2,
        want_hi: 0xfff000,
        want_lo: 0xfff,
    }, struct { v: int32, shift: integer, want_err: boolean, want_hi: int32, want_lo: int32 } { v: 0x1003000, shift: 2, want_err: true }, struct { v: int32, shift: integer, want_err: boolean, want_hi: int32, want_lo: int32 } { v: 0xfffffe, shift: 3, want_err: true }, struct { v: int32, shift: integer, want_err: boolean, want_hi: int32, want_lo: int32 } {
        v: 0x8008,
        shift: 3,
        want_hi: 0x10,
        want_lo: 0xfff,
    }, struct { v: int32, shift: integer, want_err: boolean, want_hi: int32, want_lo: int32 } {
        v: 0xfffff8,
        shift: 3,
        want_hi: 0xff8000,
        want_lo: 0xfff,
    }, struct { v: int32, shift: integer, want_err: boolean, want_hi: int32, want_lo: int32 } {
        v: 0x1006ff8,
        shift: 3,
        want_hi: 0xfff000,
        want_lo: 0xfff,
    }, struct { v: int32, shift: integer, want_err: boolean, want_hi: int32, want_lo: int32 } { v: 0x1007000, shift: 3, want_err: true }, struct { v: int32, shift: integer, want_err: boolean, want_hi: int32, want_lo: int32 } {
        v: 7,
        shift: 3,
        want_hi: 7,
        want_lo: 0,
    }, struct { v: int32, shift: integer, want_err: boolean, want_hi: int32, want_lo: int32 } {
        v: 0x8ff7,
        shift: 3,
        want_hi: 0xfff,
        want_lo: 0xfff,
    }, struct { v: int32, shift: integer, want_err: boolean, want_hi: int32, want_lo: int32 } {
        v: 0x7ff8,
        shift: 3,
        want_hi: 0,
        want_lo: 0xfff,
    }, struct { v: int32, shift: integer, want_err: boolean, want_hi: int32, want_lo: int32 } {
        v: 0xfff,
        shift: 1,
        want_hi: 1,
        want_lo: 0x7ff,
    }, struct { v: int32, shift: integer, want_err: boolean, want_hi: int32, want_lo: int32 } {
        v: 0xfff,
        shift: 2,
        want_hi: 3,
        want_lo: 0x3ff,
    }, struct { v: int32, shift: integer, want_err: boolean, want_hi: int32, want_lo: int32 } {
        v: 0xfff,
        shift: 3,
        want_hi: 7,
        want_lo: 0x1ff,
    }, struct { v: int32, shift: integer, want_err: boolean, want_hi: int32, want_lo: int32 } {
        v: 0x1ffe,
        shift: 2,
        want_hi: 2,
        want_lo: 0x7ff,
    }, struct { v: int32, shift: integer, want_err: boolean, want_hi: int32, want_lo: int32 } {
        v: 0x1ffe,
        shift: 3,
        want_hi: 6,
        want_lo: 0x3ff,
    }, struct { v: int32, shift: integer, want_err: boolean, want_hi: int32, want_lo: int32 } {
        v: 0x1fff,
        shift: 1,
        want_hi: 1,
        want_lo: 0xfff,
    }, struct { v: int32, shift: integer, want_err: boolean, want_hi: int32, want_lo: int32 } {
        v: 0x1fff,
        shift: 2,
        want_hi: 3,
        want_lo: 0x7ff,
    }, struct { v: int32, shift: integer, want_err: boolean, want_hi: int32, want_lo: int32 } {
        v: 0x1fff,
        shift: 3,
        want_hi: 7,
        want_lo: 0x3ff,
    }, struct { v: int32, shift: integer, want_err: boolean, want_hi: int32, want_lo: int32 } {
        v: 0x1001,
        shift: 1,
        want_hi: 1,
        want_lo: 0x800,
    }, struct { v: int32, shift: integer, want_err: boolean, want_hi: int32, want_lo: int32 } {
        v: 0x1001,
        shift: 2,
        want_hi: 1,
        want_lo: 0x400,
    }, struct { v: int32, shift: integer, want_err: boolean, want_hi: int32, want_lo: int32 } {
        v: 0x1001,
        shift: 3,
        want_hi: 1,
        want_lo: 0x200,
    }, struct { v: int32, shift: integer, want_err: boolean, want_hi: int32, want_lo: int32 } {
        v: 0x1000,
        shift: 0,
        want_hi: 0x1,
        want_lo: 0xfff,
    }, struct { v: int32, shift: integer, want_err: boolean, want_hi: int32, want_lo: int32 } {
        v: 0x8000,
        shift: 3,
        want_hi: 0x8,
        want_lo: 0xfff,
    }, struct { v: int32, shift: integer, want_err: boolean, want_hi: int32, want_lo: int32 } {
        v: 0xfff,
        shift: 0,
        want_hi: 0,
        want_lo: 0xfff,
    }, struct { v: int32, shift: integer, want_err: boolean, want_hi: int32, want_lo: int32 } {
        v: 0x1ffe,
        shift: 1,
        want_hi: 0,
        want_lo: 0xfff,
    }, struct { v: int32, shift: integer, want_err: boolean, want_hi: int32, want_lo: int32 } {
        v: 0x3ffc,
        shift: 2,
        want_hi: 0,
        want_lo: 0xfff,
    }, struct { v: int32, shift: integer, want_err: boolean, want_hi: int32, want_lo: int32 } {
        v: 0x10fef,
        shift: 4,
        want_hi: 0xfff,
        want_lo: 0xfff,
    }]
    for test in tests {
        let (hi, lo, err) = split_imm24u_scaled(test.v, test.shift)
        when {
            err == nil and test.want_err => {
                t.errorf("splitImm24uScaled(%v, %v) succeeded, want error", test.v, test.shift)
            }
            err != nil and not test.want_err => {
                t.errorf("splitImm24uScaled(%v, %v) failed: %v", test.v, test.shift, err)
            }
            not test.want_err => {
                {
                    let got = hi
                    let want = test.want_hi
                    if got != want {
                        t.errorf("splitImm24uScaled(%x, %x) - got hi %x, want %x", test.v, test.shift, got, want)
                    }
                }
                {
                    let got = lo
                    let want = test.want_lo
                    if got != want {
                        t.errorf("splitImm24uScaled(%x, %x) - got lo %x, want %x", test.v, test.shift, got, want)
                    }
                }
            }
        }
    }
    {
        let mutable shift = 0
        while shift <= 3 {
            {
                let mutable v = 0 as int32
                while v < 0xfff000 + (0xfff << shift) {
                    let (hi, lo, err) = split_imm24u_scaled(v, shift)
                    if err != nil {
                        t.fatalf("splitImm24uScaled(%x, %x) failed: %v", v, shift, err)
                    }
                    if hi + (lo << shift) != v {
                        t.fatalf("splitImm24uScaled(%x, %x) = (%x, %x) is incorrect", v, shift, hi, lo)
                    }
                    v = v + (1 << shift)
                }
            }
            shift += 1
        }
    }
    {
        let mutable shift = 0
        while shift <= 3 {
            let max_unshifted = (0xfff + (0xfff << shift)) as int32
            {
                let mutable v = 0 as int32
                while v <= max_unshifted {
                    let (hi, lo, err) = split_imm24u_scaled(v, shift)
                    if err != nil {
                        t.fatalf("splitImm24uScaled(%x, %x) failed: %v", v, shift, err)
                    }
                    if hi + (lo << shift) != v {
                        t.fatalf("splitImm24uScaled(%x, %x) = (%x, %x) is incorrect", v, shift, hi, lo)
                    }
                    v += 1
                }
            }
            shift += 1
        }
    }
}

//go:linkname test_large cmd/internal/obj/arm64.TestLarge
// test_large generates a very large file to verify that large
// program builds successfully, in particular, too-far
// conditional branches are fixed, and also verify that the
// instruction's pc can be correctly aligned even when branches
// need to be fixed.
export function test_large(mutable t: &testing::T) {
    if testing::short() {
        t.skip("Skip in short mode")
    }
    testenv::must_have_go_build(t)
    let mutable buf = bytes::new_buffer(([byte])::with_capacity(7000000))
    fmt::fprintln(buf, "TEXT f(SB),0,$0-0")
    fmt::fprintln(buf, "TBZ $5, R0, label")
    fmt::fprintln(buf, "CBZ R0, label")
    fmt::fprintln(buf, "BEQ label")
    fmt::fprintln(buf, "PCALIGN $128")
    fmt::fprintln(buf, "MOVD $3, R3")
    {
        let mutable i = 0
        while i < 1 << 19 {
            fmt::fprintln(buf, "MOVD R0, R1")
            i += 1
        }
    }
    fmt::fprintln(buf, "label:")
    fmt::fprintln(buf, "RET")
    let out = run_assembler(t, buf.string())
    let pattern = "0x0080\\s00128\\s\\(.*\\)\\tMOVD\\t\\$3,\\sR3"
    let (matched, err) = regexp::match_string(pattern, out as string)
    if err != nil {
        t.fatal(err)
    }
    if not matched {
        t.errorf("The alignment is not correct: %t\n", matched)
    }
}

//go:linkname test_no_ret cmd/internal/obj/arm64.TestNoRet
// Issue 20348.
export function test_no_ret(t: &testing::T) {
    run_assembler(t, "TEXT ·stub(SB),$0-0\nNOP\n")
}

//go:linkname test_pcalign cmd/internal/obj/arm64.TestPCALIGN
// test_pcalign verifies the correctness of the PCALIGN by checking if the
// code can be aligned to the alignment value.
export function test_pcalign(mutable t: &testing::T) {
    testenv::must_have_go_build(t)
    let code1 = "TEXT ·foo(SB),$0-0\nMOVD $0, R0\nPCALIGN $8\nMOVD $1, R1\nRET\n"
    let code2 = "TEXT ·foo(SB),$0-0\nMOVD $0, R0\nPCALIGN $16\nMOVD $2, R2\nRET\n"
    let out1 = "0x0008\\s00008\\s\\(.*\\)\\tMOVD\\t\\$1,\\sR1"
    let out2 = "0x0010\\s00016\\s\\(.*\\)\\tMOVD\\t\\$2,\\sR2"
    let test_cases: [struct { name: string, code: string, out: string }] = [struct { name: string, code: string, out: string } { name: "8-byte alignment", code: code1, out: out1 }, struct { name: string, code: string, out: string } { name: "16-byte alignment", code: code2, out: out2 }]
    for test in test_cases {
        let out = run_assembler(t, test.code)
        let (matched, err) = regexp::match_string(test.out, out as string)
        if err != nil {
            t.fatal(err)
        }
        if not matched {
            t.errorf("The %s testing failed!\ninput: %s\noutput: %s\n", test.name, test.code, out)
        }
    }
}

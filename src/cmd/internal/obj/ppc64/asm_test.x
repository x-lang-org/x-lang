// Copyright 2020 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// Translated from go1.27.5 src/cmd/internal/obj/ppc64/asm_test.go
module ppc64

import bytes
import fmt
import internal.buildcfg
import internal.testenv
import math
import os
import path.filepath
import regexp
import strconv
import strings
import testing
import internal.abi
import cmd.internal.obj
import cmd.internal.objabi

let platform_envs: [[string]] = [["GOOS=aix", "GOARCH=ppc64"], ["GOOS=linux", "GOARCH=ppc64"], ["GOOS=linux", "GOARCH=ppc64le"]]

const INVALID_PC_ALIGN_SRC = "\nTEXT test(SB),0,$0-0\nADD $2, R3\nPCALIGN $128\nRET\n"

const VALID_PC_ALIGN_SRC = "\nTEXT test(SB),0,$0-0\nADD $2, R3\nPCALIGN $16\nMOVD $8, R16\nADD $8, R4\nPCALIGN $32\nADD $8, R3\nPCALIGN $8\nADD $4, R8\nRET\n"

const X64PGM = "\nTEXT test(SB),0,$0-0\nOR R0, R0\nOR R0, R0\nOR R0, R0\nOR R0, R0\nOR R0, R0\nOR R0, R0\nOR R0, R0\nOR R0, R0\nOR R0, R0\nOR R0, R0\nOR R0, R0\nOR R0, R0\nOR R0, R0\nOR R0, R0\nOR R0, R0\nPNOP\n"

const X32PGM = "\nTEXT test(SB),0,$0-0\nOR R0, R0\nOR R0, R0\nOR R0, R0\nOR R0, R0\nOR R0, R0\nOR R0, R0\nOR R0, R0\nPNOP\nOR R0, R0\nOR R0, R0\nOR R0, R0\nOR R0, R0\nOR R0, R0\nOR R0, R0\nOR R0, R0\nOR R0, R0\n"

const X16PGM = "\nTEXT test(SB),0,$0-0\nOR R0, R0\nOR R0, R0\nOR R0, R0\nPNOP\nOR R0, R0\nOR R0, R0\nOR R0, R0\nOR R0, R0\nOR R0, R0\nOR R0, R0\nOR R0, R0\nOR R0, R0\nOR R0, R0\nOR R0, R0\nOR R0, R0\nOR R0, R0\n"

const X0PGM = "\nTEXT test(SB),0,$0-0\nOR R0, R0\nOR R0, R0\nOR R0, R0\nOR R0, R0\nPNOP\nOR R0, R0\nOR R0, R0\nOR R0, R0\nOR R0, R0\nOR R0, R0\nOR R0, R0\nOR R0, R0\nOR R0, R0\nOR R0, R0\nOR R0, R0\nOR R0, R0\n"

const X64PGM_A64 = "\nTEXT test(SB),0,$0-0\nOR R0, R0\nOR R0, R0\nOR R0, R0\nOR R0, R0\nOR R0, R0\nOR R0, R0\nOR R0, R0\nPNOP\nOR R0, R0\nOR R0, R0\nOR R0, R0\nOR R0, R0\nOR R0, R0\nOR R0, R0\nPNOP\n"

const X64PGM_A32 = "\nTEXT test(SB),0,$0-0\nOR R0, R0\nOR R0, R0\nOR R0, R0\nPNOP\nOR R0, R0\nOR R0, R0\nOR R0, R0\nOR R0, R0\nOR R0, R0\nOR R0, R0\nOR R0, R0\nOR R0, R0\nOR R0, R0\nOR R0, R0\nPNOP\n"

// Test that nops are inserted when crossing 64B boundaries, and
// alignment is adjusted to avoid crossing.
export function test_pfx_align(mutable t: &testing::T) {
    testenv::must_have_go_build(t)
    let dir = t.common.temp_dir()
    let pgms: [struct { text: [byte], align: string, has_nop: boolean }] = [
        struct { text: [byte], align: string, has_nop: boolean } { text: X0PGM as [byte], align: "align=0x0", has_nop: false },
        struct { text: [byte], align: string, has_nop: boolean } { text: X16PGM as [byte], align: "align=0x20", has_nop: false },
        struct { text: [byte], align: string, has_nop: boolean } { text: X32PGM as [byte], align: "align=0x40", has_nop: false },
        struct { text: [byte], align: string, has_nop: boolean } { text: X64PGM as [byte], align: "align=0x0", has_nop: true },
        struct { text: [byte], align: string, has_nop: boolean } { text: X64PGM_A64 as [byte], align: "align=0x40", has_nop: true },
        struct { text: [byte], align: string, has_nop: boolean } { text: X64PGM_A32 as [byte], align: "align=0x20", has_nop: true }
    ]
    for pgm in pgms {
        let tmpfile = filepath::join(dir, "x.s")
        let mutable err = os::write_file(tmpfile, pgm.text, 0o644)
        if err != nil {
            t.common.fatalf("can't write output: %v\n", err)
        }
        let mutable cmd = testenv::command(t, testenv::go_tool_path(t), "tool", "asm", "-S", "-o", filepath::join(dir, "test.o"), tmpfile)
        cmd.env = os::environ().appending_all(["GOOS=linux", "GOARCH=ppc64le"])
        let mutable out: [byte] = nil
        (out, err) = cmd.combined_output()
        if err != nil {
            t.common.errorf("Failed to compile %v: %v\n", pgm, err)
        }
        if not strings::contains(out as string, pgm.align) {
            t.common.errorf("Fatal, misaligned text with prefixed instructions:\n%s", out)
        }
        let has_nop = strings::contains(out as string, "00 00 00 60")
        if has_nop != pgm.has_nop {
            t.common.errorf("Fatal, prefixed instruction is missing nop padding:\n%s", out)
        }
    }
}

// test_large generates a very large file to verify that large
// program builds successfully, and branches which exceed the
// range of BC are rewritten to reach.
export function test_large(mutable t: &testing::T) {
    if testing::short() {
        t.common.skip("Skip in short mode")
    }
    testenv::must_have_go_build(t)
    let dir = t.common.temp_dir()
    let tests: [struct { jmpinsn: string, backpattern: [string], fwdpattern: [string] }] = [
        struct { jmpinsn: string, backpattern: [string], fwdpattern: [string] } { jmpinsn: "BEQ", backpattern: ["", "0x20030 131120\\s\\(.*\\)\\tBC\\t\\$4,\\sCR0EQ,\\s131128", "0x20034 131124\\s\\(.*\\)\\tJMP\\t0"], fwdpattern: ["", "0x0000 00000\\s\\(.*\\)\\tBC\\t\\$4,\\sCR0EQ,\\s8", "0x0004 00004\\s\\(.*\\)\\tJMP\\t131128"] },
        struct { jmpinsn: string, backpattern: [string], fwdpattern: [string] } { jmpinsn: "BNE", backpattern: ["", "0x20030 131120\\s\\(.*\\)\\tBC\\t\\$12,\\sCR0EQ,\\s131128", "0x20034 131124\\s\\(.*\\)\\tJMP\\t0"], fwdpattern: ["", "0x0000 00000\\s\\(.*\\)\\tBC\\t\\$12,\\sCR0EQ,\\s8", "0x0004 00004\\s\\(.*\\)\\tJMP\\t131128"] },
        struct { jmpinsn: string, backpattern: [string], fwdpattern: [string] } { jmpinsn: "BC 16,0,", backpattern: ["", "0x20030 131120\\s\\(.*\\)\\tBC\\t\\$18,\\sCR0LT,\\s131128", "0x20034 131124\\s\\(.*\\)\\tJMP\\t0"], fwdpattern: ["", "0x0000 00000\\s\\(.*\\)\\tBC\\t\\$18,\\sCR0LT,\\s8", "0x0004 00004\\s\\(.*\\)\\tJMP\\t131128"] },
        struct { jmpinsn: string, backpattern: [string], fwdpattern: [string] } { jmpinsn: "BC 18,0,", backpattern: ["", "0x20030 131120\\s\\(.*\\)\\tBC\\t\\$16,\\sCR0LT,\\s131128", "0x20034 131124\\s\\(.*\\)\\tJMP\\t0"], fwdpattern: ["", "0x0000 00000\\s\\(.*\\)\\tBC\\t\\$16,\\sCR0LT,\\s8", "0x0004 00004\\s\\(.*\\)\\tJMP\\t131128"] },
        struct { jmpinsn: string, backpattern: [string], fwdpattern: [string] } { jmpinsn: "BC 8,0,", backpattern: ["", "0x20034 131124\\s\\(.*\\)\\tBC\\t\\$8,\\sCR0LT,\\s131132", "0x20038 131128\\s\\(.*\\)\\tJMP\\t131136", "0x2003c 131132\\s\\(.*\\)\\tJMP\\t0\\n"], fwdpattern: ["", "0x0000 00000\\s\\(.*\\)\\tBC\\t\\$8,\\sCR0LT,\\s8", "0x0004 00004\\s\\(.*\\)\\tJMP\\t12", "0x0008 00008\\s\\(.*\\)\\tJMP\\t131136\\n"] }
    ]
    for test in tests {
        let mutable buf = bytes::new_buffer(([byte])::with_capacity(7000000))
        gen(buf, test.jmpinsn)
        let tmpfile = filepath::join(dir, "x.s")
        let err = os::write_file(tmpfile, buf.bytes(), 0o644)
        if err != nil {
            t.common.fatalf("can't write output: %v\n", err)
        }
        for platenv in platform_envs {
            let mutable cmd = testenv::command(t, testenv::go_tool_path(t), "tool", "asm", "-S", "-o", filepath::join(dir, "test.o"), tmpfile)
            cmd.env = os::environ().extend(platenv)
            let (out, mutable err) = cmd.combined_output()
            if err != nil {
                t.common.errorf("Assemble failed (%v): %v, output: %s", platenv, err, out)
            }
            let mutable matched: boolean = false
            (matched, err) = regexp::match_string(strings::join(test.fwdpattern, "\n\t*"), out as string)
            if err != nil {
                t.common.fatal(err)
            }
            if not matched {
                t.common.errorf("Failed to detect long forward BC fixup in (%v):%s\n", platenv, out)
            }
            (matched, err) = regexp::match_string(strings::join(test.backpattern, "\n\t*"), out as string)
            if err != nil {
                t.common.fatal(err)
            }
            if not matched {
                t.common.errorf("Failed to detect long backward BC fixup in (%v):%s\n", platenv, out)
            }
        }
    }
}

// gen generates a very large program with a very long forward and backwards conditional branch.
function gen(buf: &bytes::Buffer, jmpinsn: string) {
    fmt::fprintln(buf, "TEXT f(SB),0,$0-0")
    fmt::fprintln(buf, "label_start:")
    fmt::fprintln(buf, jmpinsn, "label_end")
    {
        let mutable i = 0
        while i < (1 << 15) + 10 {
            fmt::fprintln(buf, "MOVD R0, R1")
            i += 1
        }
    }
    fmt::fprintln(buf, jmpinsn, "label_start")
    fmt::fprintln(buf, "label_end:")
    fmt::fprintln(buf, "MOVD R0, R1")
    fmt::fprintln(buf, "RET")
}

// test_p_calign generates two asm files containing the
// PCALIGN directive, to verify correct values are and
// accepted, and incorrect values are flagged in error.
export function test_p_calign(mutable t: &testing::T) {
    let pattern8 = "0x...8\\s.*ADD\\s..,\\sR8"
    let pattern16 = "0x...[80]\\s.*MOVD\\s..,\\sR16"
    let pattern32 = "0x...0\\s.*ADD\\s..,\\sR3"
    testenv::must_have_go_build(t)
    let dir = t.common.temp_dir()
    let mutable tmpfile = filepath::join(dir, "x.s")
    let mutable err = os::write_file(tmpfile, VALID_PC_ALIGN_SRC as [byte], 0o644)
    if err != nil {
        t.common.fatalf("can't write output: %v\n", err)
    }
    let mutable cmd = testenv::command(t, testenv::go_tool_path(t), "tool", "asm", "-o", filepath::join(dir, "x.o"), "-S", tmpfile)
    cmd.env = os::environ().appending_all(["GOARCH=ppc64le", "GOOS=linux"])
    let mutable out: [byte] = nil
    (out, err) = cmd.combined_output()
    if err != nil {
        t.common.errorf("Build failed: %v, output: %s", err, out)
    }
    let mutable matched: boolean = false
    (matched, err) = regexp::match_string(pattern8, out as string)
    if err != nil {
        t.common.fatal(err)
    }
    if not matched {
        t.common.errorf("The 8 byte alignment is not correct: %t, output:%s\n", matched, out)
    }
    (matched, err) = regexp::match_string(pattern16, out as string)
    if err != nil {
        t.common.fatal(err)
    }
    if not matched {
        t.common.errorf("The 16 byte alignment is not correct: %t, output:%s\n", matched, out)
    }
    (matched, err) = regexp::match_string(pattern32, out as string)
    if err != nil {
        t.common.fatal(err)
    }
    if not matched {
        t.common.errorf("The 32 byte alignment is not correct: %t, output:%s\n", matched, out)
    }
    tmpfile = filepath::join(dir, "xi.s")
    err = os::write_file(tmpfile, INVALID_PC_ALIGN_SRC as [byte], 0o644)
    if err != nil {
        t.common.fatalf("can't write output: %v\n", err)
    }
    cmd = testenv::command(t, testenv::go_tool_path(t), "tool", "asm", "-o", filepath::join(dir, "xi.o"), "-S", tmpfile)
    cmd.env = os::environ().appending_all(["GOARCH=ppc64le", "GOOS=linux"])
    (out, err) = cmd.combined_output()
    if not strings::contains(out as string, "Unexpected alignment") {
        t.common.errorf("Invalid alignment not detected for PCALIGN\n")
    }
}

// Verify register constants are correctly aligned. Much of the ppc64 assembler assumes masking out significant
// bits will produce a valid register number:
// REG_Rx & 31 == x
// REG_Fx & 31 == x
// REG_Vx & 31 == x
// REG_VSx & 63 == x
// REG_SPRx & 1023 == x
// REG_CRx & 7 == x
// VR and FPR disjointly overlap VSR, interpreting as VSR registers should produce the correctly overlapped VSR.
// REG_FPx & 63 == x
// REG_Vx & 63 == x + 32
export function test_reg_value_alignment(mutable t: &testing::T) {
    let tst_func = function(rstart: integer, rend: integer, msk: integer, mutable rout: integer) {
        {
            let mutable i = rstart
            while i <= rend {
                if i & msk != rout {
                    t.common.errorf("%v is not aligned to 0x%X (expected %d, got %d)\n", rconv(i), msk, rout, rstart & msk)
                }
                rout += 1
                i += 1
            }
        }
    }
    let test_type: [struct { rstart: integer, rend: integer, msk: integer, rout: integer }] = [struct { rstart: integer, rend: integer, msk: integer, rout: integer } {
        rstart: REG_VS0,
        rend: REG_VS63,
        msk: 63,
        rout: 0,
    }, struct { rstart: integer, rend: integer, msk: integer, rout: integer } {
        rstart: REG_R0,
        rend: REG_R31,
        msk: 31,
        rout: 0,
    }, struct { rstart: integer, rend: integer, msk: integer, rout: integer } {
        rstart: REG_F0,
        rend: REG_F31,
        msk: 31,
        rout: 0,
    }, struct { rstart: integer, rend: integer, msk: integer, rout: integer } {
        rstart: REG_V0,
        rend: REG_V31,
        msk: 31,
        rout: 0,
    }, struct { rstart: integer, rend: integer, msk: integer, rout: integer } {
        rstart: REG_V0,
        rend: REG_V31,
        msk: 63,
        rout: 32,
    }, struct { rstart: integer, rend: integer, msk: integer, rout: integer } {
        rstart: REG_F0,
        rend: REG_F31,
        msk: 63,
        rout: 0,
    }, struct { rstart: integer, rend: integer, msk: integer, rout: integer } {
        rstart: REG_SPR0,
        rend: REG_SPR0 + 1023,
        msk: 1023,
        rout: 0,
    }, struct { rstart: integer, rend: integer, msk: integer, rout: integer } {
        rstart: REG_CR0,
        rend: REG_CR7,
        msk: 7,
        rout: 0,
    }, struct { rstart: integer, rend: integer, msk: integer, rout: integer } {
        rstart: REG_CR0_LT,
        rend: REG_CR7_SO,
        msk: 31,
        rout: 0,
    }]
    for t in test_type {
        tst_func(t.rstart, t.rend, t.msk, t.rout)
    }
}

// Verify interesting obj.Addr arguments are classified correctly.
export function test_addr_classifier(mutable t: &testing::T) {
    struct Cmplx {
        pic: integer,
        pic_dyn: integer,
        dyn: integer,
        nonpic: integer,
    }
    let tsts: [struct { arg: obj::Addr, output: any }; 65] = [
        struct { arg: obj::Addr, output: any } { arg: obj::Addr { type: obj::TYPE_REG, reg: REG_R1 }, output: C_REG },
        struct { arg: obj::Addr, output: any } { arg: obj::Addr { type: obj::TYPE_REG, reg: REG_R2 }, output: C_REGP },
        struct { arg: obj::Addr, output: any } { arg: obj::Addr { type: obj::TYPE_REG, reg: REG_F1 }, output: C_FREG },
        struct { arg: obj::Addr, output: any } { arg: obj::Addr { type: obj::TYPE_REG, reg: REG_F2 }, output: C_FREGP },
        struct { arg: obj::Addr, output: any } { arg: obj::Addr { type: obj::TYPE_REG, reg: REG_V2 }, output: C_VREG },
        struct { arg: obj::Addr, output: any } { arg: obj::Addr { type: obj::TYPE_REG, reg: REG_VS1 }, output: C_VSREG },
        struct { arg: obj::Addr, output: any } { arg: obj::Addr { type: obj::TYPE_REG, reg: REG_VS2 }, output: C_VSREGP },
        struct { arg: obj::Addr, output: any } { arg: obj::Addr { type: obj::TYPE_REG, reg: REG_CR }, output: C_CREG },
        struct { arg: obj::Addr, output: any } { arg: obj::Addr { type: obj::TYPE_REG, reg: REG_CR1 }, output: C_CREG },
        struct { arg: obj::Addr, output: any } { arg: obj::Addr { type: obj::TYPE_REG, reg: REG_CR1_SO }, output: C_CRBIT },
        struct { arg: obj::Addr, output: any } { arg: obj::Addr { type: obj::TYPE_REG, reg: REG_SPR0 }, output: C_SPR },
        struct { arg: obj::Addr, output: any } { arg: obj::Addr { type: obj::TYPE_REG, reg: REG_SPR0 + 8 }, output: C_LR },
        struct { arg: obj::Addr, output: any } { arg: obj::Addr { type: obj::TYPE_REG, reg: REG_SPR0 + 9 }, output: C_CTR },
        struct { arg: obj::Addr, output: any } { arg: obj::Addr { type: obj::TYPE_REG, reg: REG_FPSCR }, output: C_FPSCR },
        struct { arg: obj::Addr, output: any } { arg: obj::Addr { type: obj::TYPE_REG, reg: REG_A1 }, output: C_AREG },
        struct { arg: obj::Addr, output: any } { arg: obj::Addr { type: obj::TYPE_MEM, name: obj::NAME_GOTREF }, output: C_ADDR },
        struct { arg: obj::Addr, output: any } { arg: obj::Addr { type: obj::TYPE_MEM, name: obj::NAME_TOCREF }, output: C_ADDR },
        struct { arg: obj::Addr, output: any } { arg: obj::Addr { type: obj::TYPE_MEM, name: obj::NAME_EXTERN, sym: &obj::LSym { type: objabi::STLSBSS } }, output: Cmplx { pic: C_TLS_IE, pic_dyn: C_TLS_IE, dyn: C_TLS_LE, nonpic: C_TLS_LE } },
        struct { arg: obj::Addr, output: any } { arg: obj::Addr { type: obj::TYPE_MEM, name: obj::NAME_EXTERN, sym: &obj::LSym { type: objabi::SDATA } }, output: C_ADDR },
        struct { arg: obj::Addr, output: any } { arg: obj::Addr { type: obj::TYPE_MEM, name: obj::NAME_AUTO }, output: C_SOREG },
        struct { arg: obj::Addr, output: any } { arg: obj::Addr { type: obj::TYPE_MEM, name: obj::NAME_AUTO, offset: BIG }, output: C_LOREG },
        struct { arg: obj::Addr, output: any } { arg: obj::Addr { type: obj::TYPE_MEM, name: obj::NAME_AUTO, offset: -BIG - 1 }, output: C_LOREG },
        struct { arg: obj::Addr, output: any } { arg: obj::Addr { type: obj::TYPE_MEM, name: obj::NAME_PARAM }, output: C_SOREG },
        struct { arg: obj::Addr, output: any } { arg: obj::Addr { type: obj::TYPE_MEM, name: obj::NAME_PARAM, offset: BIG }, output: C_LOREG },
        struct { arg: obj::Addr, output: any } { arg: obj::Addr { type: obj::TYPE_MEM, name: obj::NAME_PARAM, offset: -BIG - 33 }, output: C_LOREG },
        struct { arg: obj::Addr, output: any } { arg: obj::Addr { type: obj::TYPE_MEM, name: obj::NAME_NONE }, output: C_ZOREG },
        struct { arg: obj::Addr, output: any } { arg: obj::Addr { type: obj::TYPE_MEM, name: obj::NAME_NONE, index: REG_R4 }, output: C_XOREG },
        struct { arg: obj::Addr, output: any } { arg: obj::Addr { type: obj::TYPE_MEM, name: obj::NAME_NONE, offset: 1 }, output: C_SOREG },
        struct { arg: obj::Addr, output: any } { arg: obj::Addr { type: obj::TYPE_MEM, name: obj::NAME_NONE, offset: BIG }, output: C_LOREG },
        struct { arg: obj::Addr, output: any } { arg: obj::Addr { type: obj::TYPE_MEM, name: obj::NAME_NONE, offset: -BIG - 33 }, output: C_LOREG },
        struct { arg: obj::Addr, output: any } { arg: obj::Addr { type: obj::TYPE_TEXTSIZE }, output: C_TEXTSIZE },
        struct { arg: obj::Addr, output: any } { arg: obj::Addr { type: obj::TYPE_FCONST, val: 0.0 }, output: C_ZCON },
        struct { arg: obj::Addr, output: any } { arg: obj::Addr { type: obj::TYPE_FCONST, val: math::float64frombits(0x8000000000000000) }, output: C_S16_CON },
        struct { arg: obj::Addr, output: any } { arg: obj::Addr { type: obj::TYPE_ADDR, reg: REG_R0, name: obj::NAME_NONE, offset: 1 }, output: C_SACON },
        struct { arg: obj::Addr, output: any } { arg: obj::Addr { type: obj::TYPE_ADDR, reg: REG_R0, name: obj::NAME_NONE, offset: BIG }, output: C_LACON },
        struct { arg: obj::Addr, output: any } { arg: obj::Addr { type: obj::TYPE_ADDR, reg: REG_R0, name: obj::NAME_NONE, offset: -BIG - 1 }, output: C_LACON },
        struct { arg: obj::Addr, output: any } { arg: obj::Addr { type: obj::TYPE_ADDR, reg: REG_R0, name: obj::NAME_NONE, offset: 1 << 32 }, output: C_DACON },
        struct { arg: obj::Addr, output: any } { arg: obj::Addr { type: obj::TYPE_ADDR, name: obj::NAME_EXTERN, sym: &obj::LSym { type: objabi::SDATA } }, output: C_LACON },
        struct { arg: obj::Addr, output: any } { arg: obj::Addr { type: obj::TYPE_ADDR, name: obj::NAME_STATIC, sym: &obj::LSym { type: objabi::SDATA } }, output: C_LACON },
        struct { arg: obj::Addr, output: any } { arg: obj::Addr { type: obj::TYPE_ADDR, reg: REG_R0, name: obj::NAME_AUTO, offset: 1 }, output: C_SACON },
        struct { arg: obj::Addr, output: any } { arg: obj::Addr { type: obj::TYPE_ADDR, reg: REG_R0, name: obj::NAME_AUTO, offset: BIG }, output: C_LACON },
        struct { arg: obj::Addr, output: any } { arg: obj::Addr { type: obj::TYPE_ADDR, reg: REG_R0, name: obj::NAME_AUTO, offset: -BIG - 1 }, output: C_LACON },
        struct { arg: obj::Addr, output: any } { arg: obj::Addr { type: obj::TYPE_ADDR, reg: REG_R0, name: obj::NAME_PARAM, offset: 1 }, output: C_SACON },
        struct { arg: obj::Addr, output: any } { arg: obj::Addr { type: obj::TYPE_ADDR, reg: REG_R0, name: obj::NAME_PARAM, offset: BIG }, output: C_LACON },
        struct { arg: obj::Addr, output: any } { arg: obj::Addr { type: obj::TYPE_ADDR, reg: REG_R0, name: obj::NAME_PARAM, offset: -BIG - 33 }, output: C_LACON },
        struct { arg: obj::Addr, output: any } { arg: obj::Addr { type: obj::TYPE_CONST, name: obj::NAME_NONE, offset: 0 }, output: C_ZCON },
        struct { arg: obj::Addr, output: any } { arg: obj::Addr { type: obj::TYPE_CONST, name: obj::NAME_NONE, offset: 1 }, output: C_U1_CON },
        struct { arg: obj::Addr, output: any } { arg: obj::Addr { type: obj::TYPE_CONST, name: obj::NAME_NONE, offset: 2 }, output: C_U2_CON },
        struct { arg: obj::Addr, output: any } { arg: obj::Addr { type: obj::TYPE_CONST, name: obj::NAME_NONE, offset: 4 }, output: C_U3_CON },
        struct { arg: obj::Addr, output: any } { arg: obj::Addr { type: obj::TYPE_CONST, name: obj::NAME_NONE, offset: 8 }, output: C_U4_CON },
        struct { arg: obj::Addr, output: any } { arg: obj::Addr { type: obj::TYPE_CONST, name: obj::NAME_NONE, offset: 16 }, output: C_U5_CON },
        struct { arg: obj::Addr, output: any } { arg: obj::Addr { type: obj::TYPE_CONST, name: obj::NAME_NONE, offset: 32 }, output: C_U8_CON },
        struct { arg: obj::Addr, output: any } { arg: obj::Addr { type: obj::TYPE_CONST, name: obj::NAME_NONE, offset: 1 << 14 }, output: C_U15_CON },
        struct { arg: obj::Addr, output: any } { arg: obj::Addr { type: obj::TYPE_CONST, name: obj::NAME_NONE, offset: 1 << 15 }, output: C_U16_CON },
        struct { arg: obj::Addr, output: any } { arg: obj::Addr { type: obj::TYPE_CONST, name: obj::NAME_NONE, offset: 1 + (1 << 16) }, output: C_U31_CON },
        struct { arg: obj::Addr, output: any } { arg: obj::Addr { type: obj::TYPE_CONST, name: obj::NAME_NONE, offset: 1 << 31 }, output: C_U32_CON },
        struct { arg: obj::Addr, output: any } { arg: obj::Addr { type: obj::TYPE_CONST, name: obj::NAME_NONE, offset: 1 << 32 }, output: C_S34_CON },
        struct { arg: obj::Addr, output: any } { arg: obj::Addr { type: obj::TYPE_CONST, name: obj::NAME_NONE, offset: 1 << 33 }, output: C_64_CON },
        struct { arg: obj::Addr, output: any } { arg: obj::Addr { type: obj::TYPE_CONST, name: obj::NAME_NONE, offset: -1 }, output: C_S16_CON },
        struct { arg: obj::Addr, output: any } { arg: obj::Addr { type: obj::TYPE_CONST, name: obj::NAME_NONE, offset: -0x10001 }, output: C_S32_CON },
        struct { arg: obj::Addr, output: any } { arg: obj::Addr { type: obj::TYPE_CONST, name: obj::NAME_NONE, offset: 0x10001 }, output: C_U31_CON },
        struct { arg: obj::Addr, output: any } { arg: obj::Addr { type: obj::TYPE_CONST, name: obj::NAME_NONE, offset: -(1 << 33) }, output: C_S34_CON },
        struct { arg: obj::Addr, output: any } { arg: obj::Addr { type: obj::TYPE_CONST, name: obj::NAME_NONE, offset: -(1 << 34) }, output: C_64_CON },
        struct { arg: obj::Addr, output: any } { arg: obj::Addr { type: obj::TYPE_BRANCH, sym: &obj::LSym { type: objabi::SDATA } }, output: Cmplx { pic: C_BRA, pic_dyn: C_BRAPIC, dyn: C_BRAPIC, nonpic: C_BRA } },
        struct { arg: obj::Addr, output: any } { arg: obj::Addr { type: obj::TYPE_BRANCH }, output: C_BRA }
    ]
    let mutable pic_ctxt9 = Ctxt9 { ctxt: &obj::Link { flag_shared: true, arch: &linkppc64 }, autosize: 0 }
    let mutable pic_dyn_ctxt9 = Ctxt9 { ctxt: &obj::Link { flag_shared: true, flag_dynlink: true, arch: &linkppc64 }, autosize: 0 }
    let mutable dyn_ctxt9 = Ctxt9 { ctxt: &obj::Link { flag_dynlink: true, arch: &linkppc64 }, autosize: 0 }
    let mutable nonpic_ctxt9 = Ctxt9 { ctxt: &obj::Link { arch: &linkppc64 }, autosize: 0 }
    let mutable ctxts: [&Ctxt9; 4] = [&pic_ctxt9, &pic_dyn_ctxt9, &dyn_ctxt9, &nonpic_ctxt9]
    let name: [string; 4] = ["pic", "pic_dyn", "dyn", "nonpic"]
    for tst in tsts {
        let mutable expect: [integer] = nil
        when tst.output is {
            Cmplx => {
                let v = assert_as<Cmplx>(tst.output)
                expect = [v.pic, v.pic_dyn, v.dyn, v.nonpic]
            }
            integer => {
                expect = [assert_as<integer>(tst.output), assert_as<integer>(tst.output), assert_as<integer>(tst.output), assert_as<integer>(tst.output)]
            }
        }
        for i in 0..<ctxts.length() {
            {
                let output = ctxts[i].aclass(&tst.arg)
                if output != expect[i] {
                    t.common.errorf("%s.aclass(%v) = %v, expected %v\n", name[i], tst.arg, d_rconv(output), d_rconv(expect[i]))
                }
            }
        }
    }
}

// The optab size should remain constant when reinitializing the PPC64 assembler backend.
export function test_optab_reinit(mutable t: &testing::T) {
    buildcfg::goos = "linux"
    buildcfg::goarch = "ppc64le"
    buildcfg::goppc64 = 8
    buildop(nil)
    let optab_len = optab.length()
    buildcfg::goppc64 = 9
    buildop(nil)
    let reinit_optab_len = optab.length()
    if reinit_optab_len != optab_len {
        t.common.errorf("rerunning buildop changes optab size from %d to %d", optab_len, reinit_optab_len)
    }
}

// A tail call is lowered to "MOVD Rx, CTR; BR (CTR)". runtime.asyncPreempt
// does not preserve CTR, and its resume sequence leaves CTR holding the resume
// PC, so a task preempted anywhere between the load of CTR and the branch
// would resume by branching to the wrong place (for a preemption at the branch
// itself, to that very instruction, spinning there forever). Check that the
// whole sequence is marked as an unsafe point. See go.dev/issue/78576.
const TAIL_CALL_SRC = "\n// 4 = NOSPLIT, 512 = NOFRAME (see textflag.h).\nTEXT ·leafNoFrame(SB),4|512,$0-0\n\tMOVD\t$0, R3\n\tRET\t(R3)\n\nTEXT ·leafFrame(SB),4,$8-0\n\tMOVD\t$0, R3\n\tRET\t(R3)\n\nTEXT ·nonLeaf(SB),4,$8-0\n\tCALL\t·leafNoFrame(SB)\n\tMOVD\t$0, R3\n\tRET\t(R3)\n\n// A tail call that is not the last instruction in the function,\n// to check that the unsafe point ends at the branch and does not\n// swallow the rest of the function.\nTEXT ·leafNoFrameCond(SB),4|512,$0-0\n\tCMP\tR3, $0\n\tBEQ\tskip\n\tRET\t(R3)\nskip:\n\tMOVD\t$0, R3\n\tRET\n"

export function test_tail_call_unsafe_point(mutable t: &testing::T) {
    testenv::must_have_go_build(t)
    let dir = t.common.temp_dir()
    let tmpfile = filepath::join(dir, "x.s")
    {
        let err = os::write_file(tmpfile, TAIL_CALL_SRC as [byte], 0o644)
        if err != nil {
            t.common.fatalf("can't write output: %v\n", err)
        }
    }
    for goarch in ["ppc64", "ppc64le"] {
        let mutable cmd = testenv::command(t, testenv::go_tool_path(t), "tool", "asm", "-o", filepath::join(dir, "x.o"), "-S", tmpfile)
        cmd.env = os::environ().appending_all(["GOARCH=" + goarch, "GOOS=linux"])
        let (out, err) = cmd.combined_output()
        if err != nil {
            t.common.fatalf("GOARCH=%s: assembly failed: %v, output:\n%s", goarch, err, out)
        }
        let mutable branches = 0
        let mutable sym = ""
        let mutable unsafe_point = abi::UNSAFE_POINT_SAFE as int64
        let mutable at_branch = false
        let end_func = function() {
            if sym != "" and unsafe_point != abi::UNSAFE_POINT_SAFE {
                t.common.errorf("GOARCH=%s: %s: unsafe point %d at end of function, want %d", goarch, sym, unsafe_point, abi::UNSAFE_POINT_SAFE)
            }
        }
        for line in strings::split(out as string, "\n") {
            let f = strings::fields(line)
            when {
                f.length() >= 2 and f[1] == "STEXT" => {
                    end_func()
                    (sym, unsafe_point, at_branch) = (f[0], abi::UNSAFE_POINT_SAFE, false)
                }
                f.length() < 4 or not strings::has_prefix(f[2], "(") => {
                }
                f.length() >= 6 and f[3] == "PCDATA" and f[4] == fmt::sprintf("$%d,", abi::PCDATA_UNSAFE_POINT) => {
                    let (v, err) = strconv::parse_int(strings::trim_prefix(f[5], "$"), 10, 64)
                    if err != nil {
                        t.common.fatalf("GOARCH=%s: can't parse %q: %v", goarch, line, err)
                    }
                    unsafe_point = v
                }
                f[3] == "PCDATA" or f[3] == "FUNCDATA" or f[3] == "TEXT" => {
                }
                f.length() >= 5 and f[3] == "JMP" and f[4] == "CTR" => {
                    branches += 1
                    at_branch = true
                    if unsafe_point != abi::UNSAFE_POINT_UNSAFE {
                        t.common.errorf("GOARCH=%s: %s\n\tbranch through CTR has unsafe point %d, want %d", goarch, strings::trim_space(line), unsafe_point, abi::UNSAFE_POINT_UNSAFE)
                    }
                }
                at_branch => {
                    at_branch = false
                    if unsafe_point != abi::UNSAFE_POINT_SAFE {
                        t.common.errorf("GOARCH=%s: %s\n\tinstruction after branch through CTR has unsafe point %d, want %d", goarch, strings::trim_space(line), unsafe_point, abi::UNSAFE_POINT_SAFE)
                    }
                }
            }
        }
        end_func()
        {
            let want = strings::count(TAIL_CALL_SRC, "RET\t(R3)")
            if branches != want {
                t.common.errorf("GOARCH=%s: found %d branches through CTR, want %d; output:\n%s", goarch, branches, want, out)
            }
        }
    }
}

// Copyright 2018 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// Translated from go1.27.5 src/cmd/internal/obj/x86/asm_test.go
module x86

import cmd.internal.obj
import cmd.internal.objabi
import internal.testenv
import os
import path.filepath
import regexp
import strings
import testing

struct OclassTest {
    arg: &obj::Addr,
    want: integer,
}

let mutable oclass_tests_amd64: [&OclassTest]

let mutable oclass_tests386: [&OclassTest]

function init() {
    let mutable ctxt = obj::Link {}
    instinit(&ctxt)
    let reg_addr = function(reg: int16) -> &obj::Addr {
        return &obj::Addr { type: obj::TYPE_REG, reg: reg }
    }
    let imm_addr = function(v: int64) -> &obj::Addr {
        return &obj::Addr { type: obj::TYPE_CONST, offset: v }
    }
    let reg_list_addr = function(reg_from: int16, reg_to: int16) -> &obj::Addr {
        return &obj::Addr { type: obj::TYPE_REGLIST, offset: encode_register_range(reg_from, reg_to) }
    }
    let mem_addr = function(base: int16, index: int16) -> &obj::Addr {
        return &obj::Addr { type: obj::TYPE_MEM, reg: base, index: index }
    }
    let oclass_tests_common: [&OclassTest] = [
        &OclassTest { arg: &obj::Addr { type: obj::TYPE_NONE }, want: YNONE },
        &OclassTest { arg: &obj::Addr { type: obj::TYPE_BRANCH }, want: YBR },
        &OclassTest { arg: &obj::Addr { type: obj::TYPE_TEXTSIZE }, want: YTEXTSIZE },
        &OclassTest { arg: &obj::Addr { type: obj::TYPE_INDIR, name: obj::NAME_EXTERN }, want: YINDIR },
        &OclassTest { arg: &obj::Addr { type: obj::TYPE_INDIR, name: obj::NAME_GOTREF }, want: YINDIR },
        &OclassTest { arg: &obj::Addr { type: obj::TYPE_ADDR, name: obj::NAME_AUTO }, want: YIAUTO },
        &OclassTest { arg: &obj::Addr { type: obj::TYPE_ADDR, name: obj::NAME_PARAM }, want: YIAUTO },
        &OclassTest { arg: &obj::Addr { type: obj::TYPE_ADDR, name: obj::NAME_EXTERN }, want: YIAUTO },
        &OclassTest { arg: &obj::Addr { type: obj::TYPE_ADDR, sym: &obj::LSym { name: "runtime.duff" } }, want: YI32 },
        &OclassTest { arg: &obj::Addr { type: obj::TYPE_ADDR, offset: 4 }, want: YU7 },
        &OclassTest { arg: &obj::Addr { type: obj::TYPE_ADDR, offset: 255 }, want: YU8 },
        &OclassTest { arg: imm_addr(0), want: YI0 }, &OclassTest { arg: imm_addr(1), want: YI1 },
        &OclassTest { arg: imm_addr(2), want: YU2 }, &OclassTest { arg: imm_addr(3), want: YU2 },
        &OclassTest { arg: imm_addr(4), want: YU7 }, &OclassTest { arg: imm_addr(86), want: YU7 },
        &OclassTest { arg: imm_addr(127), want: YU7 },
        &OclassTest { arg: imm_addr(128), want: YU8 },
        &OclassTest { arg: imm_addr(200), want: YU8 },
        &OclassTest { arg: imm_addr(255), want: YU8 },
        &OclassTest { arg: imm_addr(-1), want: YI8 },
        &OclassTest { arg: imm_addr(-100), want: YI8 },
        &OclassTest { arg: imm_addr(-128), want: YI8 },
        &OclassTest { arg: reg_addr(REG_AL), want: YAL },
        &OclassTest { arg: reg_addr(REG_AX), want: YAX },
        &OclassTest { arg: reg_addr(REG_DL), want: YRB },
        &OclassTest { arg: reg_addr(REG_DH), want: YRB },
        &OclassTest { arg: reg_addr(REG_BH), want: YRB },
        &OclassTest { arg: reg_addr(REG_CL), want: YCL },
        &OclassTest { arg: reg_addr(REG_CX), want: YCX },
        &OclassTest { arg: reg_addr(REG_DX), want: YRX },
        &OclassTest { arg: reg_addr(REG_BX), want: YRX },
        &OclassTest { arg: reg_addr(REG_F0), want: YF0 },
        &OclassTest { arg: reg_addr(REG_F3), want: YRF },
        &OclassTest { arg: reg_addr(REG_F7), want: YRF },
        &OclassTest { arg: reg_addr(REG_M0), want: YMR },
        &OclassTest { arg: reg_addr(REG_M3), want: YMR },
        &OclassTest { arg: reg_addr(REG_M7), want: YMR },
        &OclassTest { arg: reg_addr(REG_X0), want: YXR0 },
        &OclassTest { arg: reg_addr(REG_X6), want: YXR },
        &OclassTest { arg: reg_addr(REG_X13), want: YXR },
        &OclassTest { arg: reg_addr(REG_X20), want: YXR_EVEX },
        &OclassTest { arg: reg_addr(REG_X31), want: YXR_EVEX },
        &OclassTest { arg: reg_addr(REG_Y0), want: YYR },
        &OclassTest { arg: reg_addr(REG_Y6), want: YYR },
        &OclassTest { arg: reg_addr(REG_Y13), want: YYR },
        &OclassTest { arg: reg_addr(REG_Y20), want: YYR_EVEX },
        &OclassTest { arg: reg_addr(REG_Y31), want: YYR_EVEX },
        &OclassTest { arg: reg_addr(REG_Z0), want: YZR },
        &OclassTest { arg: reg_addr(REG_Z6), want: YZR },
        &OclassTest { arg: reg_addr(REG_K0), want: YK0 },
        &OclassTest { arg: reg_addr(REG_K5), want: YKNOT0 },
        &OclassTest { arg: reg_addr(REG_K7), want: YKNOT0 },
        &OclassTest { arg: reg_addr(REG_CS), want: YCS },
        &OclassTest { arg: reg_addr(REG_SS), want: YSS },
        &OclassTest { arg: reg_addr(REG_DS), want: YDS },
        &OclassTest { arg: reg_addr(REG_ES), want: YES },
        &OclassTest { arg: reg_addr(REG_FS), want: YFS },
        &OclassTest { arg: reg_addr(REG_GS), want: YGS },
        &OclassTest { arg: reg_addr(REG_TLS), want: YTLS },
        &OclassTest { arg: reg_addr(REG_GDTR), want: YGDTR },
        &OclassTest { arg: reg_addr(REG_IDTR), want: YIDTR },
        &OclassTest { arg: reg_addr(REG_LDTR), want: YLDTR },
        &OclassTest { arg: reg_addr(REG_MSW), want: YMSW },
        &OclassTest { arg: reg_addr(REG_TASK), want: YTASK },
        &OclassTest { arg: reg_addr(REG_CR0), want: YCR0 },
        &OclassTest { arg: reg_addr(REG_CR5), want: YCR5 },
        &OclassTest { arg: reg_addr(REG_CR8), want: YCR8 },
        &OclassTest { arg: reg_addr(REG_DR0), want: YDR0 },
        &OclassTest { arg: reg_addr(REG_DR5), want: YDR5 },
        &OclassTest { arg: reg_addr(REG_DR7), want: YDR7 },
        &OclassTest { arg: reg_addr(REG_TR0), want: YTR0 },
        &OclassTest { arg: reg_addr(REG_TR5), want: YTR5 },
        &OclassTest { arg: reg_addr(REG_TR7), want: YTR7 },
        &OclassTest { arg: reg_list_addr(REG_X0, REG_X3), want: YXR_EVEX_MULTI4 },
        &OclassTest { arg: reg_list_addr(REG_X4, REG_X7), want: YXR_EVEX_MULTI4 },
        &OclassTest { arg: reg_list_addr(REG_Y0, REG_Y3), want: YYR_EVEX_MULTI4 },
        &OclassTest { arg: reg_list_addr(REG_Y4, REG_Y7), want: YYR_EVEX_MULTI4 },
        &OclassTest { arg: reg_list_addr(REG_Z0, REG_Z3), want: YZR_MULTI4 },
        &OclassTest { arg: reg_list_addr(REG_Z4, REG_Z7), want: YZR_MULTI4 },
        &OclassTest { arg: mem_addr(REG_AL, REG_NONE), want: YM },
        &OclassTest { arg: mem_addr(REG_AL, REG_SI), want: YM },
        &OclassTest { arg: mem_addr(REG_SI, REG_CX), want: YM },
        &OclassTest { arg: mem_addr(REG_DI, REG_X0), want: YXVM },
        &OclassTest { arg: mem_addr(REG_DI, REG_X7), want: YXVM },
        &OclassTest { arg: mem_addr(REG_DI, REG_Y0), want: YYVM },
        &OclassTest { arg: mem_addr(REG_DI, REG_Y7), want: YYVM },
        &OclassTest { arg: mem_addr(REG_DI, REG_Z0), want: YZVM },
        &OclassTest { arg: mem_addr(REG_DI, REG_Z7), want: YZVM }
    ]
    oclass_tests_amd64 = [
        &OclassTest { arg: imm_addr(-200), want: YS32 },
        &OclassTest { arg: imm_addr(500), want: YS32 },
        &OclassTest { arg: imm_addr(0x7FFFFFFF), want: YS32 },
        &OclassTest { arg: imm_addr(0x7FFFFFFF + 1), want: YI32 },
        &OclassTest { arg: imm_addr(0xFFFFFFFF), want: YI32 },
        &OclassTest { arg: imm_addr(0xFFFFFFFF + 1), want: YI64 },
        &OclassTest { arg: reg_addr(REG_BPB), want: YRB },
        &OclassTest { arg: reg_addr(REG_SIB), want: YRB },
        &OclassTest { arg: reg_addr(REG_DIB), want: YRB },
        &OclassTest { arg: reg_addr(REG_R8_B), want: YRB },
        &OclassTest { arg: reg_addr(REG_R12_B), want: YRB },
        &OclassTest { arg: reg_addr(REG_R8), want: YRL },
        &OclassTest { arg: reg_addr(REG_R13), want: YRL },
        &OclassTest { arg: reg_addr(REG_R15), want: YRL },
        &OclassTest { arg: reg_addr(REG_SP), want: YRL },
        &OclassTest { arg: reg_addr(REG_SI), want: YRL },
        &OclassTest { arg: reg_addr(REG_DI), want: YRL },
        &OclassTest { arg: reg_addr(REG_Z13), want: YZR },
        &OclassTest { arg: reg_addr(REG_Z20), want: YZR },
        &OclassTest { arg: reg_addr(REG_Z31), want: YZR },
        &OclassTest { arg: reg_list_addr(REG_X10, REG_X13), want: YXR_EVEX_MULTI4 },
        &OclassTest { arg: reg_list_addr(REG_X24, REG_X27), want: YXR_EVEX_MULTI4 },
        &OclassTest { arg: reg_list_addr(REG_Y10, REG_Y13), want: YYR_EVEX_MULTI4 },
        &OclassTest { arg: reg_list_addr(REG_Y24, REG_Y27), want: YYR_EVEX_MULTI4 },
        &OclassTest { arg: reg_list_addr(REG_Z10, REG_Z13), want: YZR_MULTI4 },
        &OclassTest { arg: reg_list_addr(REG_Z24, REG_Z27), want: YZR_MULTI4 },
        &OclassTest { arg: mem_addr(REG_DI, REG_X20), want: YXVM_EVEX },
        &OclassTest { arg: mem_addr(REG_DI, REG_X27), want: YXVM_EVEX },
        &OclassTest { arg: mem_addr(REG_DI, REG_Y20), want: YYVM_EVEX },
        &OclassTest { arg: mem_addr(REG_DI, REG_Y27), want: YYVM_EVEX },
        &OclassTest { arg: mem_addr(REG_DI, REG_Z20), want: YZVM },
        &OclassTest { arg: mem_addr(REG_DI, REG_Z27), want: YZVM }
    ]
    oclass_tests386 = [
        &OclassTest { arg: &obj::Addr { type: obj::TYPE_ADDR, name: obj::NAME_EXTERN, sym: &obj::LSym {} }, want: YI32 },
        &OclassTest { arg: imm_addr(-200), want: YI32 },
        &OclassTest { arg: reg_addr(REG_SP), want: YRL32 },
        &OclassTest { arg: reg_addr(REG_SI), want: YRL32 },
        &OclassTest { arg: reg_addr(REG_DI), want: YRL32 }
    ]
    oclass_tests_amd64 = oclass_tests_amd64.extend(oclass_tests_common)
    oclass_tests386 = oclass_tests386.extend(oclass_tests_common)
}

export function test_oclass(mutable t: &testing::T) {
    let run_test = function(mutable t: &testing::T, ctxt: &obj::Link, tests: [&OclassTest]) {
        let mutable p = obj::Prog {}
        for test in tests {
            let have = oclass(ctxt, &p, test.arg)
            if have != test.want {
                t.errorf("oclass(%q):\nhave: %d\nwant: %d", obj::dconv(&p, test.arg), have, test.want)
            }
        }
    }
    t.run("linux/AMD64", function(t: &testing::T) {
        let mutable ctxt_amd64 = obj::linknew(&linkamd64)
        ctxt_amd64.headtype = objabi::HLINUX
        run_test(t, ctxt_amd64, oclass_tests_amd64)
    })
    t.run("linux/386", function(t: &testing::T) {
        let mutable ctxt386 = obj::linknew(&link386)
        ctxt386.headtype = objabi::HLINUX
        run_test(t, ctxt386, oclass_tests386)
    })
}

export function test_register_list_enc_dec(mutable t: &testing::T) {
    let tests: [struct { printed: string, reg0: int16, reg1: int16 }] = [
        struct { printed: string, reg0: int16, reg1: int16 } { printed: "[R10-R13]", reg0: REG_R10, reg1: REG_R13 },
        struct { printed: string, reg0: int16, reg1: int16 } { printed: "[X0-AX]", reg0: REG_X0, reg1: REG_AX },
        struct { printed: string, reg0: int16, reg1: int16 } { printed: "[X0-X3]", reg0: REG_X0, reg1: REG_X3 },
        struct { printed: string, reg0: int16, reg1: int16 } { printed: "[X21-X24]", reg0: REG_X21, reg1: REG_X24 },
        struct { printed: string, reg0: int16, reg1: int16 } { printed: "[Y0-Y3]", reg0: REG_Y0, reg1: REG_Y3 },
        struct { printed: string, reg0: int16, reg1: int16 } { printed: "[Y21-Y24]", reg0: REG_Y21, reg1: REG_Y24 },
        struct { printed: string, reg0: int16, reg1: int16 } { printed: "[Z0-Z3]", reg0: REG_Z0, reg1: REG_Z3 },
        struct { printed: string, reg0: int16, reg1: int16 } { printed: "[Z21-Z24]", reg0: REG_Z21, reg1: REG_Z24 }
    ]
    for test in tests {
        let enc = encode_register_range(test.reg0, test.reg1)
        let (reg0, reg1) = decode_register_range(enc)
        if reg0 as int16 != test.reg0 {
            t.errorf("%s reg0 mismatch: have %d, want %d", test.printed, reg0, test.reg0)
        }
        if reg1 as int16 != test.reg1 {
            t.errorf("%s reg1 mismatch: have %d, want %d", test.printed, reg1, test.reg1)
        }
        let want_printed = test.printed
        if rlconv(enc) != want_printed {
            t.errorf("%s string mismatch: have %s, want %s", test.printed, rlconv(enc), want_printed)
        }
    }
}

export function test_reg_index(mutable t: &testing::T) {
    let tests: [struct { reg_from: integer, reg_to: integer }] = [
        struct { reg_from: integer, reg_to: integer } { reg_from: REG_AL, reg_to: REG_R15_B },
        struct { reg_from: integer, reg_to: integer } { reg_from: REG_AX, reg_to: REG_R15 },
        struct { reg_from: integer, reg_to: integer } { reg_from: REG_M0, reg_to: REG_M7 },
        struct { reg_from: integer, reg_to: integer } { reg_from: REG_K0, reg_to: REG_K7 },
        struct { reg_from: integer, reg_to: integer } { reg_from: REG_X0, reg_to: REG_X31 },
        struct { reg_from: integer, reg_to: integer } { reg_from: REG_Y0, reg_to: REG_Y31 },
        struct { reg_from: integer, reg_to: integer } { reg_from: REG_Z0, reg_to: REG_Z31 }
    ]
    for test in tests {
        {
            let mutable index = 0
            let mutable reg = test.reg_from
            while reg <= test.reg_to {
                let have = reg_index(reg as int16)
                let want = index
                if have != want {
                    let reg_name = rconv(reg)
                    t.errorf("regIndex(%s):\nhave: %d\nwant: %d", reg_name, have, want)
                }
                (index, reg) = (index + 1, reg + 1)
            }
        }
    }
}

// test_pcalign verifies the correctness of the PCALIGN by checking if the
// code can be aligned to the alignment value.
export function test_pcalign(mutable t: &testing::T) {
    testenv::must_have_go_build(t)
    let dir = t.temp_dir()
    let tmpfile = filepath::join(dir, "test.s")
    let tmpout = filepath::join(dir, "test.o")
    let test_cases: [struct { name: string, code: string, out: string }] = [struct { name: string, code: string, out: string } { name: "8-byte alignment", code: "TEXT ·foo(SB),$0-0\nMOVQ $0, AX\nPCALIGN $8\nMOVQ $1, BX\nRET\n", out: "0x0008\\s00008\\s\\(.*\\)\\tMOVQ\\t\\$1,\\sBX" }, struct { name: string, code: string, out: string } { name: "16-byte alignment", code: "TEXT ·foo(SB),$0-0\nMOVQ $0, AX\nPCALIGN $16\nMOVQ $2, CX\nRET\n", out: "0x0010\\s00016\\s\\(.*\\)\\tMOVQ\\t\\$2,\\sCX" }, struct { name: string, code: string, out: string } { name: "long forward jump to PCALIGN", code: "TEXT ·foo(SB),$0-0\nJMP skip\n" + strings::repeat("BYTE $0xcc\n", 136) + "skip:\nPCALIGN $64\nRET\n", out: "0x0000\\s00000\\s\\(.*\\)\\tJMP\\t141" }]
    for test in test_cases {
        {
            let err = os::write_file(tmpfile, test.code as [byte], 0o644)
            if err != nil {
                t.fatal(err)
            }
        }
        let mutable cmd = testenv::command(t, testenv::go_tool_path(t), "tool", "asm", "-S", "-o", tmpout, tmpfile)
        cmd.env = os::environ().appending_all(["GOARCH=amd64", "GOOS=linux"])
        let (out, mutable err) = cmd.combined_output()
        if err != nil {
            t.errorf("The %s build failed: %v, output: %s", test.name, err, out)
            continue
        }
        let mutable matched: boolean = false
        (matched, err) = regexp::match_string(test.out, out as string)
        if err != nil {
            t.fatal(err)
        }
        if not matched {
            t.errorf("The %s testing failed!\ninput: %s\noutput: %s\n", test.name, test.code, out)
        }
    }
}

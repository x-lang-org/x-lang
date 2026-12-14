// Copyright 2015 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// Translated from go1.27.5 src/cmd/asm/internal/asm/operand_test.go
module asm

import internal.buildcfg
import strings
import testing
import cmd.asm.internal.arch
import cmd.asm.internal.lex
import cmd.internal.obj

function set_arch(goarch: string) -> (&arch::Arch, &obj::Link) {
    buildcfg::goos = "linux"
    buildcfg::goarch = goarch
    let architecture = arch::set(goarch, false)
    if architecture == nil {
        panic("asm: unrecognized architecture " + goarch)
    }
    let mutable ctxt = obj::linknew(architecture.link_arch)
    ctxt.pkgpath = "pkg"
    return (architecture, ctxt)
}

function new_parser_inner(goarch: string) -> &Parser {
    let (architecture, ctxt) = set_arch(goarch)
    return new_parser(ctxt, architecture, nil)
}

// try_parse executes parse func in panicOnError=true context.
// parse is expected to call any parsing methods that may panic.
// Returns error gathered from recover; nil if no parse errors occurred.
// For unexpected panics, calls t.Fatal.
function try_parse(mutable t: &testing::T, parse: () -> unit) -> Error {
    let mutable err: Error = nil
    panic_on_error = true
    defer function() {
        panic_on_error = false
        let e = recover()
        let mutable ok: boolean = false
        {
            (err, ok) = try_as<Error>(e)
            if e != nil and not ok {
                t.common.fatal(e)
            }
        }
    }()
    parse()
    return nil
}

function test_bad_operand_parser(mutable t: &testing::T, mutable parser: &Parser, tests: [BadOperandTest]) {
    for test in tests {
        let err = try_parse(t, function() {
            parser.start(lex::tokenize(test.input))
            let mutable addr = obj::Addr {}
            parser.operand(&addr)
        })
        when {
            err == nil => {
                t.common.errorf("fail at %s: got no errors; expected %s\n", test.input, test.error)
            }
            not strings::contains(err.error(), test.error) => {
                t.common.errorf("fail at %s: got %s; expected %s", test.input, err, test.error)
            }
        }
    }
}

function test_operand_parser(mutable t: &testing::T, mutable parser: &Parser, tests: [OperandTest]) {
    for test in tests {
        parser.start(lex::tokenize(test.input))
        let mutable addr = obj::Addr {}
        parser.operand(&addr)
        let mutable result: string = ""
        if parser.allow_abi {
            result = obj::dconv_with_abi_detail(&empty_prog, &addr)
        } else {
            result = obj::dconv(&empty_prog, &addr)
        }
        if result != test.output {
            t.common.errorf("fail at %s: got %s; expected %s\n", test.input, result, test.output)
        }
    }
}

export function test_amd64_operand_parser(t: &testing::T) {
    let mutable parser = new_parser_inner("amd64")
    test_operand_parser(t, parser, amd64_operand_tests)
    test_bad_operand_parser(t, parser, amd64_bad_operand_tests)
    parser.allow_abi = true
    test_operand_parser(t, parser, amd64_runtime_operand_tests)
    test_bad_operand_parser(t, parser, amd64_bad_operand_runtime_tests)
}

export function test386_operand_parser(t: &testing::T) {
    let parser = new_parser_inner("386")
    test_operand_parser(t, parser, x86_operand_tests)
}

export function test_arm_operand_parser(t: &testing::T) {
    let parser = new_parser_inner("arm")
    test_operand_parser(t, parser, arm_operand_tests)
}

export function test_arm64_operand_parser(t: &testing::T) {
    let parser = new_parser_inner("arm64")
    test_operand_parser(t, parser, arm64_operand_tests)
}

export function test_ppc64_operand_parser(t: &testing::T) {
    let parser = new_parser_inner("ppc64")
    test_operand_parser(t, parser, ppc64_operand_tests)
}

export function test_mips_operand_parser(t: &testing::T) {
    let parser = new_parser_inner("mips")
    test_operand_parser(t, parser, mips_operand_tests)
}

export function test_mips64_operand_parser(t: &testing::T) {
    let parser = new_parser_inner("mips64")
    test_operand_parser(t, parser, mips64_operand_tests)
}

export function test_loong64_operand_parser(t: &testing::T) {
    let parser = new_parser_inner("loong64")
    test_operand_parser(t, parser, loong64_operand_tests)
}

export function test_s390_x_operand_parser(t: &testing::T) {
    let parser = new_parser_inner("s390x")
    test_operand_parser(t, parser, s390x_operand_tests)
}

export function test_func_address(mutable t: &testing::T) {
    struct Subtest {
        arch: string,
        tests: [OperandTest],
    }
    for sub in [
        Subtest { arch: "amd64", tests: amd64_operand_tests },
        Subtest { arch: "386", tests: x86_operand_tests },
        Subtest { arch: "arm", tests: arm_operand_tests },
        Subtest { arch: "arm64", tests: arm64_operand_tests },
        Subtest { arch: "ppc64", tests: ppc64_operand_tests },
        Subtest { arch: "mips", tests: mips_operand_tests },
        Subtest { arch: "mips64", tests: mips64_operand_tests },
        Subtest { arch: "loong64", tests: loong64_operand_tests },
        Subtest { arch: "s390x", tests: s390x_operand_tests }
    ] {
        t.run(sub.arch, function(mutable t: &testing::T) {
            let mutable parser = new_parser_inner(sub.arch)
            for test in sub.tests {
                parser.start(lex::tokenize(test.input))
                let (name, _, ok) = parser.func_address()
                let is_func_sym = strings::has_suffix(test.input, "(SB)") and not strings::contains(test.input, "<>")
                let mutable want_name = ""
                if is_func_sym {
                    want_name = test.output[..<test.output.length() - 4]
                    if strings::has_prefix(want_name, "$") or strings::has_prefix(want_name, "*") {
                        want_name = want_name[1..]
                    }
                    {
                        let i = strings::index(want_name, "+")
                        if i >= 0 {
                            want_name = want_name[..<i]
                        }
                    }
                }
                if ok != is_func_sym or name != want_name {
                    t.common.errorf("fail at %s as function address: got %s, %v; expected %s, %v", test.input, name, ok, want_name, is_func_sym)
                }
            }
        })
    }
}

struct OperandTest {
    input: string,
    output: string,
}

struct BadOperandTest {
    input: string,
    error: string,
}

let amd64_operand_tests: [OperandTest] = [
    OperandTest { input: "$(-1.0)", output: "$(-1.0)" },
    OperandTest { input: "$(0.0)", output: "$(0.0)" },
    OperandTest { input: "$(0x2000000+116)", output: "$33554548" },
    OperandTest { input: "$(0x3F<<7)", output: "$8064" },
    OperandTest { input: "$(112+8)", output: "$120" },
    OperandTest { input: "$(1<<63)", output: "$-9223372036854775808" },
    OperandTest { input: "$-1", output: "$-1" }, OperandTest { input: "$0", output: "$0" },
    OperandTest { input: "$0-0", output: "$0" },
    OperandTest { input: "$0-16", output: "$-16" },
    OperandTest { input: "$0x000FFFFFFFFFFFFF", output: "$4503599627370495" },
    OperandTest { input: "$0x01", output: "$1" }, OperandTest { input: "$0x02", output: "$2" },
    OperandTest { input: "$0x04", output: "$4" },
    OperandTest { input: "$0x3FE", output: "$1022" },
    OperandTest { input: "$0x7fffffe00000", output: "$140737486258176" },
    OperandTest { input: "$0xfffffffffffff001", output: "$-4095" },
    OperandTest { input: "$1", output: "$1" }, OperandTest { input: "$1.0", output: "$(1.0)" },
    OperandTest { input: "$10", output: "$10" },
    OperandTest { input: "$1000", output: "$1000" },
    OperandTest { input: "$1000000", output: "$1000000" },
    OperandTest { input: "$1000000000", output: "$1000000000" },
    OperandTest { input: "$__tsan_func_enter(SB)", output: "$__tsan_func_enter(SB)" },
    OperandTest { input: "$main(SB)", output: "$main(SB)" },
    OperandTest { input: "$masks<>(SB)", output: "$masks<>(SB)" },
    OperandTest { input: "$setg_gcc<>(SB)", output: "$setg_gcc<>(SB)" },
    OperandTest { input: "$shifts<>(SB)", output: "$shifts<>(SB)" },
    OperandTest { input: "$~(1<<63)", output: "$9223372036854775807" },
    OperandTest { input: "$~0x3F", output: "$-64" },
    OperandTest { input: "$~15", output: "$-16" },
    OperandTest { input: "(((8)&0xf)*4)(SP)", output: "32(SP)" },
    OperandTest { input: "(((8-14)&0xf)*4)(SP)", output: "40(SP)" },
    OperandTest { input: "(6+8)(AX)", output: "14(AX)" },
    OperandTest { input: "(8*4)(BP)", output: "32(BP)" },
    OperandTest { input: "(AX)", output: "(AX)" },
    OperandTest { input: "(AX)(CX*8)", output: "(AX)(CX*8)" },
    OperandTest { input: "(BP)(CX*4)", output: "(BP)(CX*4)" },
    OperandTest { input: "(BP)(DX*4)", output: "(BP)(DX*4)" },
    OperandTest { input: "(BP)(R8*4)", output: "(BP)(R8*4)" },
    OperandTest { input: "(BX)", output: "(BX)" },
    OperandTest { input: "(DI)", output: "(DI)" },
    OperandTest { input: "(DI)(BX*1)", output: "(DI)(BX*1)" },
    OperandTest { input: "(DX)", output: "(DX)" },
    OperandTest { input: "(R9)", output: "(R9)" },
    OperandTest { input: "(R9)(BX*8)", output: "(R9)(BX*8)" },
    OperandTest { input: "(SI)", output: "(SI)" },
    OperandTest { input: "(SI)(BX*1)", output: "(SI)(BX*1)" },
    OperandTest { input: "(SI)(DX*1)", output: "(SI)(DX*1)" },
    OperandTest { input: "(SP)", output: "(SP)" },
    OperandTest { input: "(SP)(AX*4)", output: "(SP)(AX*4)" },
    OperandTest { input: "32(SP)(BX*2)", output: "32(SP)(BX*2)" },
    OperandTest { input: "32323(SP)(R8*4)", output: "32323(SP)(R8*4)" },
    OperandTest { input: "+3(PC)", output: "3(PC)" },
    OperandTest { input: "-1(DI)(BX*1)", output: "-1(DI)(BX*1)" },
    OperandTest { input: "-3(PC)", output: "-3(PC)" },
    OperandTest { input: "-64(SI)(BX*1)", output: "-64(SI)(BX*1)" },
    OperandTest { input: "-96(SI)(BX*1)", output: "-96(SI)(BX*1)" },
    OperandTest { input: "AL", output: "AL" }, OperandTest { input: "AX", output: "AX" },
    OperandTest { input: "BP", output: "BP" }, OperandTest { input: "BX", output: "BX" },
    OperandTest { input: "CX", output: "CX" }, OperandTest { input: "DI", output: "DI" },
    OperandTest { input: "DX", output: "DX" }, OperandTest { input: "R10", output: "R10" },
    OperandTest { input: "R10", output: "R10" }, OperandTest { input: "R11", output: "R11" },
    OperandTest { input: "R12", output: "R12" }, OperandTest { input: "R13", output: "R13" },
    OperandTest { input: "R14", output: "R14" }, OperandTest { input: "R15", output: "R15" },
    OperandTest { input: "R8", output: "R8" }, OperandTest { input: "R9", output: "R9" },
    OperandTest { input: "g", output: "R14" }, OperandTest { input: "SI", output: "SI" },
    OperandTest { input: "SP", output: "SP" }, OperandTest { input: "X0", output: "X0" },
    OperandTest { input: "X1", output: "X1" }, OperandTest { input: "X10", output: "X10" },
    OperandTest { input: "X11", output: "X11" }, OperandTest { input: "X12", output: "X12" },
    OperandTest { input: "X13", output: "X13" }, OperandTest { input: "X14", output: "X14" },
    OperandTest { input: "X15", output: "X15" }, OperandTest { input: "X2", output: "X2" },
    OperandTest { input: "X3", output: "X3" }, OperandTest { input: "X4", output: "X4" },
    OperandTest { input: "X5", output: "X5" }, OperandTest { input: "X6", output: "X6" },
    OperandTest { input: "X7", output: "X7" }, OperandTest { input: "X8", output: "X8" },
    OperandTest { input: "X9", output: "X9" },
    OperandTest { input: "_expand_key_128<>(SB)", output: "_expand_key_128<>(SB)" },
    OperandTest { input: "_seek<>(SB)", output: "_seek<>(SB)" },
    OperandTest { input: "a2+16(FP)", output: "a2+16(FP)" },
    OperandTest { input: "addr2+24(FP)", output: "addr2+24(FP)" },
    OperandTest { input: "asmcgocall<>(SB)", output: "asmcgocall<>(SB)" },
    OperandTest { input: "b+24(FP)", output: "b+24(FP)" },
    OperandTest { input: "b_len+32(FP)", output: "b_len+32(FP)" },
    OperandTest { input: "racecall<>(SB)", output: "racecall<>(SB)" },
    OperandTest { input: "rcv_name+20(FP)", output: "rcv_name+20(FP)" },
    OperandTest { input: "retoffset+28(FP)", output: "retoffset+28(FP)" },
    OperandTest { input: "runtime·_GetStdHandle(SB)", output: "runtime._GetStdHandle(SB)" },
    OperandTest { input: "sync\u2215atomic·AddInt64(SB)", output: "sync/atomic.AddInt64(SB)" },
    OperandTest { input: "timeout+20(FP)", output: "timeout+20(FP)" },
    OperandTest { input: "ts+16(FP)", output: "ts+16(FP)" },
    OperandTest { input: "x+24(FP)", output: "x+24(FP)" },
    OperandTest { input: "x·y(SB)", output: "x.y(SB)" },
    OperandTest { input: "x·y(SP)", output: "x.y(SP)" },
    OperandTest { input: "x·y+8(SB)", output: "x.y+8(SB)" },
    OperandTest { input: "x·y+8(SP)", output: "x.y+8(SP)" },
    OperandTest { input: "y+56(FP)", output: "y+56(FP)" },
    OperandTest { input: "·AddUint32(SB)", output: "pkg.AddUint32(SB)" },
    OperandTest { input: "·callReflect(SB)", output: "pkg.callReflect(SB)" },
    OperandTest { input: "[X0-X0]", output: "[X0-X0]" },
    OperandTest { input: "[ Z9 - Z12 ]", output: "[Z9-Z12]" },
    OperandTest { input: "[X0-AX]", output: "[X0-AX]" },
    OperandTest { input: "[AX-X0]", output: "[AX-X0]" },
    OperandTest { input: "[):[o-FP", output: "" }
]

let amd64_runtime_operand_tests: [OperandTest] = [OperandTest { input: "$bar<ABI0>(SB)", output: "$bar<ABI0>(SB)" }, OperandTest { input: "$foo<ABIInternal>(SB)", output: "$foo<ABIInternal>(SB)" }]

let amd64_bad_operand_tests: [BadOperandTest] = [
    BadOperandTest { input: "[", error: "register list: expected ']', found EOF" },
    BadOperandTest { input: "[4", error: "register list: bad low register in `[4`" },
    BadOperandTest { input: "[]", error: "register list: bad low register in `[]`" },
    BadOperandTest { input: "[f-x]", error: "register list: bad low register in `[f`" },
    BadOperandTest { input: "[r10-r13]", error: "register list: bad low register in `[r10`" },
    BadOperandTest { input: "[k3-k6]", error: "register list: bad low register in `[k3`" },
    BadOperandTest { input: "[X0]", error: "register list: expected '-' after `[X0`, found ']'" },
    BadOperandTest { input: "[X0-]", error: "register list: bad high register in `[X0-]`" },
    BadOperandTest { input: "[X0-x]", error: "register list: bad high register in `[X0-x`" },
    BadOperandTest { input: "[X0-X1-X2]", error: "register list: expected ']' after `[X0-X1`, found '-'" },
    BadOperandTest { input: "[X0,X3]", error: "register list: expected '-' after `[X0`, found ','" },
    BadOperandTest { input: "[X0,X1,X2,X3]", error: "register list: expected '-' after `[X0`, found ','" },
    BadOperandTest { input: "$foo<ABI0>", error: "ABI selector only permitted when compiling runtime, reference was to \"foo\"" }
]

let amd64_bad_operand_runtime_tests: [BadOperandTest] = [BadOperandTest { input: "$foo<bletch>", error: "malformed ABI selector \"bletch\" in reference to \"foo\"" }]

let x86_operand_tests: [OperandTest] = [
    OperandTest { input: "$(2.928932188134524e-01)", output: "$(0.29289321881345243)" },
    OperandTest { input: "$-1", output: "$-1" }, OperandTest { input: "$0", output: "$0" },
    OperandTest { input: "$0x00000000", output: "$0" },
    OperandTest { input: "$runtime·badmcall(SB)", output: "$runtime.badmcall(SB)" },
    OperandTest { input: "$setg_gcc<>(SB)", output: "$setg_gcc<>(SB)" },
    OperandTest { input: "$~15", output: "$-16" },
    OperandTest { input: "(-64*1024+104)(SP)", output: "-65432(SP)" },
    OperandTest { input: "(0*4)(BP)", output: "(BP)" },
    OperandTest { input: "(1*4)(DI)", output: "4(DI)" },
    OperandTest { input: "(4*4)(BP)", output: "16(BP)" },
    OperandTest { input: "(AX)", output: "(AX)" },
    OperandTest { input: "(BP)(CX*4)", output: "(BP)(CX*4)" },
    OperandTest { input: "(BP*8)", output: "0(BP*8)" },
    OperandTest { input: "(BX)", output: "(BX)" },
    OperandTest { input: "(SP)", output: "(SP)" }, OperandTest { input: "*AX", output: "AX" },
    OperandTest { input: "*runtime·_GetStdHandle(SB)", output: "*runtime._GetStdHandle(SB)" },
    OperandTest { input: "-(4+12)(DI)", output: "-16(DI)" },
    OperandTest { input: "-1(DI)(BX*1)", output: "-1(DI)(BX*1)" },
    OperandTest { input: "-96(DI)(BX*1)", output: "-96(DI)(BX*1)" },
    OperandTest { input: "0(AX)", output: "(AX)" },
    OperandTest { input: "0(BP)", output: "(BP)" },
    OperandTest { input: "0(BX)", output: "(BX)" },
    OperandTest { input: "4(AX)", output: "4(AX)" }, OperandTest { input: "AL", output: "AL" },
    OperandTest { input: "AX", output: "AX" }, OperandTest { input: "BP", output: "BP" },
    OperandTest { input: "BX", output: "BX" }, OperandTest { input: "CX", output: "CX" },
    OperandTest { input: "DI", output: "DI" }, OperandTest { input: "DX", output: "DX" },
    OperandTest { input: "F0", output: "F0" }, OperandTest { input: "GS", output: "GS" },
    OperandTest { input: "SI", output: "SI" }, OperandTest { input: "SP", output: "SP" },
    OperandTest { input: "X0", output: "X0" }, OperandTest { input: "X1", output: "X1" },
    OperandTest { input: "X2", output: "X2" }, OperandTest { input: "X3", output: "X3" },
    OperandTest { input: "X4", output: "X4" }, OperandTest { input: "X5", output: "X5" },
    OperandTest { input: "X6", output: "X6" }, OperandTest { input: "X7", output: "X7" },
    OperandTest { input: "asmcgocall<>(SB)", output: "asmcgocall<>(SB)" },
    OperandTest { input: "ax+4(FP)", output: "ax+4(FP)" },
    OperandTest { input: "ptime-12(SP)", output: "ptime-12(SP)" },
    OperandTest { input: "runtime·_NtWaitForSingleObject(SB)", output: "runtime._NtWaitForSingleObject(SB)" },
    OperandTest { input: "s(FP)", output: "s(FP)" },
    OperandTest { input: "sec+4(FP)", output: "sec+4(FP)" },
    OperandTest { input: "shifts<>(SB)(CX*8)", output: "shifts<>(SB)(CX*8)" },
    OperandTest { input: "x+4(FP)", output: "x+4(FP)" },
    OperandTest { input: "·AddUint32(SB)", output: "pkg.AddUint32(SB)" },
    OperandTest { input: "·reflectcall(SB)", output: "pkg.reflectcall(SB)" },
    OperandTest { input: "[):[o-FP", output: "" }
]

let arm_operand_tests: [OperandTest] = [
    OperandTest { input: "$0", output: "$0" }, OperandTest { input: "$256", output: "$256" },
    OperandTest { input: "(R0)", output: "(R0)" },
    OperandTest { input: "(R11)", output: "(R11)" },
    OperandTest { input: "(g)", output: "(g)" },
    OperandTest { input: "-12(R4)", output: "-12(R4)" },
    OperandTest { input: "0(PC)", output: "0(PC)" },
    OperandTest { input: "1024", output: "1024" },
    OperandTest { input: "12(R(1))", output: "12(R1)" },
    OperandTest { input: "12(R13)", output: "12(R13)" },
    OperandTest { input: "R0", output: "R0" },
    OperandTest { input: "R0->(32-1)", output: "R0->31" },
    OperandTest { input: "R0<<R1", output: "R0<<R1" },
    OperandTest { input: "R0>>R(1)", output: "R0>>R1" },
    OperandTest { input: "R0@>(32-1)", output: "R0@>31" },
    OperandTest { input: "R1", output: "R1" }, OperandTest { input: "R11", output: "R11" },
    OperandTest { input: "R12", output: "R12" }, OperandTest { input: "R13", output: "R13" },
    OperandTest { input: "R14", output: "R14" }, OperandTest { input: "R15", output: "R15" },
    OperandTest { input: "R1<<2(R3)", output: "R1<<2(R3)" },
    OperandTest { input: "R(1)<<2(R(3))", output: "R1<<2(R3)" },
    OperandTest { input: "R2", output: "R2" }, OperandTest { input: "R3", output: "R3" },
    OperandTest { input: "R4", output: "R4" }, OperandTest { input: "R(4)", output: "R4" },
    OperandTest { input: "R5", output: "R5" }, OperandTest { input: "R6", output: "R6" },
    OperandTest { input: "R7", output: "R7" }, OperandTest { input: "R8", output: "R8" },
    OperandTest { input: "[R0,R1,g,R15]", output: "[R0,R1,g,R15]" },
    OperandTest { input: "[R0-R7]", output: "[R0,R1,R2,R3,R4,R5,R6,R7]" },
    OperandTest { input: "[R(0)-R(7)]", output: "[R0,R1,R2,R3,R4,R5,R6,R7]" },
    OperandTest { input: "[R0]", output: "[R0]" },
    OperandTest { input: "[R1-R12]", output: "[R1,R2,R3,R4,R5,R6,R7,R8,R9,g,R11,R12]" },
    OperandTest { input: "armCAS64(SB)", output: "armCAS64(SB)" },
    OperandTest { input: "asmcgocall<>(SB)", output: "asmcgocall<>(SB)" },
    OperandTest { input: "c+28(FP)", output: "c+28(FP)" },
    OperandTest { input: "g", output: "g" },
    OperandTest { input: "gosave<>(SB)", output: "gosave<>(SB)" },
    OperandTest { input: "retlo+12(FP)", output: "retlo+12(FP)" },
    OperandTest { input: "runtime·gogo(SB)", output: "runtime.gogo(SB)" },
    OperandTest { input: "·AddUint32(SB)", output: "pkg.AddUint32(SB)" },
    OperandTest { input: "(R1, R3)", output: "(R1, R3)" },
    OperandTest { input: "[R0,R1,g,R15", output: "" },
    OperandTest { input: "[):[o-FP", output: "" },
    OperandTest { input: "[):[R0-FP", output: "" }, OperandTest { input: "(", output: "" }
]

let ppc64_operand_tests: [OperandTest] = [
    OperandTest { input: "$((1<<63)-1)", output: "$9223372036854775807" },
    OperandTest { input: "$(-64*1024)", output: "$-65536" },
    OperandTest { input: "$(1024 * 8)", output: "$8192" },
    OperandTest { input: "$-1", output: "$-1" },
    OperandTest { input: "$-24(R4)", output: "$-24(R4)" },
    OperandTest { input: "$0", output: "$0" },
    OperandTest { input: "$0(R1)", output: "$(R1)" },
    OperandTest { input: "$0.5", output: "$(0.5)" },
    OperandTest { input: "$0x7000", output: "$28672" },
    OperandTest { input: "$0x88888eef", output: "$2290650863" },
    OperandTest { input: "$1", output: "$1" },
    OperandTest { input: "$_main<>(SB)", output: "$_main<>(SB)" },
    OperandTest { input: "$argframe(FP)", output: "$argframe(FP)" },
    OperandTest { input: "$runtime·tlsg(SB)", output: "$runtime.tlsg(SB)" },
    OperandTest { input: "$~3", output: "$-4" },
    OperandTest { input: "(-288-3*8)(R1)", output: "-312(R1)" },
    OperandTest { input: "(16)(R7)", output: "16(R7)" },
    OperandTest { input: "(8)(g)", output: "8(g)" },
    OperandTest { input: "(CTR)", output: "(CTR)" },
    OperandTest { input: "(R0)", output: "(R0)" },
    OperandTest { input: "(R3)", output: "(R3)" },
    OperandTest { input: "(R4)", output: "(R4)" },
    OperandTest { input: "(R5)", output: "(R5)" },
    OperandTest { input: "(R5)(R6*1)", output: "(R5)(R6*1)" },
    OperandTest { input: "(R5+R6)", output: "(R5)(R6)" },
    OperandTest { input: "-1(R4)", output: "-1(R4)" },
    OperandTest { input: "-1(R5)", output: "-1(R5)" },
    OperandTest { input: "6(PC)", output: "6(PC)" },
    OperandTest { input: "CR7", output: "CR7" }, OperandTest { input: "CTR", output: "CTR" },
    OperandTest { input: "VS0", output: "VS0" }, OperandTest { input: "VS1", output: "VS1" },
    OperandTest { input: "VS2", output: "VS2" }, OperandTest { input: "VS3", output: "VS3" },
    OperandTest { input: "VS4", output: "VS4" }, OperandTest { input: "VS5", output: "VS5" },
    OperandTest { input: "VS6", output: "VS6" }, OperandTest { input: "VS7", output: "VS7" },
    OperandTest { input: "VS8", output: "VS8" }, OperandTest { input: "VS9", output: "VS9" },
    OperandTest { input: "VS10", output: "VS10" },
    OperandTest { input: "VS11", output: "VS11" },
    OperandTest { input: "VS12", output: "VS12" },
    OperandTest { input: "VS13", output: "VS13" },
    OperandTest { input: "VS14", output: "VS14" },
    OperandTest { input: "VS15", output: "VS15" },
    OperandTest { input: "VS16", output: "VS16" },
    OperandTest { input: "VS17", output: "VS17" },
    OperandTest { input: "VS18", output: "VS18" },
    OperandTest { input: "VS19", output: "VS19" },
    OperandTest { input: "VS20", output: "VS20" },
    OperandTest { input: "VS21", output: "VS21" },
    OperandTest { input: "VS22", output: "VS22" },
    OperandTest { input: "VS23", output: "VS23" },
    OperandTest { input: "VS24", output: "VS24" },
    OperandTest { input: "VS25", output: "VS25" },
    OperandTest { input: "VS26", output: "VS26" },
    OperandTest { input: "VS27", output: "VS27" },
    OperandTest { input: "VS28", output: "VS28" },
    OperandTest { input: "VS29", output: "VS29" },
    OperandTest { input: "VS30", output: "VS30" },
    OperandTest { input: "VS31", output: "VS31" },
    OperandTest { input: "VS32", output: "VS32" },
    OperandTest { input: "VS33", output: "VS33" },
    OperandTest { input: "VS34", output: "VS34" },
    OperandTest { input: "VS35", output: "VS35" },
    OperandTest { input: "VS36", output: "VS36" },
    OperandTest { input: "VS37", output: "VS37" },
    OperandTest { input: "VS38", output: "VS38" },
    OperandTest { input: "VS39", output: "VS39" },
    OperandTest { input: "VS40", output: "VS40" },
    OperandTest { input: "VS41", output: "VS41" },
    OperandTest { input: "VS42", output: "VS42" },
    OperandTest { input: "VS43", output: "VS43" },
    OperandTest { input: "VS44", output: "VS44" },
    OperandTest { input: "VS45", output: "VS45" },
    OperandTest { input: "VS46", output: "VS46" },
    OperandTest { input: "VS47", output: "VS47" },
    OperandTest { input: "VS48", output: "VS48" },
    OperandTest { input: "VS49", output: "VS49" },
    OperandTest { input: "VS50", output: "VS50" },
    OperandTest { input: "VS51", output: "VS51" },
    OperandTest { input: "VS52", output: "VS52" },
    OperandTest { input: "VS53", output: "VS53" },
    OperandTest { input: "VS54", output: "VS54" },
    OperandTest { input: "VS55", output: "VS55" },
    OperandTest { input: "VS56", output: "VS56" },
    OperandTest { input: "VS57", output: "VS57" },
    OperandTest { input: "VS58", output: "VS58" },
    OperandTest { input: "VS59", output: "VS59" },
    OperandTest { input: "VS60", output: "VS60" },
    OperandTest { input: "VS61", output: "VS61" },
    OperandTest { input: "VS62", output: "VS62" },
    OperandTest { input: "VS63", output: "VS63" }, OperandTest { input: "V0", output: "V0" },
    OperandTest { input: "V1", output: "V1" }, OperandTest { input: "V2", output: "V2" },
    OperandTest { input: "V3", output: "V3" }, OperandTest { input: "V4", output: "V4" },
    OperandTest { input: "V5", output: "V5" }, OperandTest { input: "V6", output: "V6" },
    OperandTest { input: "V7", output: "V7" }, OperandTest { input: "V8", output: "V8" },
    OperandTest { input: "V9", output: "V9" }, OperandTest { input: "V10", output: "V10" },
    OperandTest { input: "V11", output: "V11" }, OperandTest { input: "V12", output: "V12" },
    OperandTest { input: "V13", output: "V13" }, OperandTest { input: "V14", output: "V14" },
    OperandTest { input: "V15", output: "V15" }, OperandTest { input: "V16", output: "V16" },
    OperandTest { input: "V17", output: "V17" }, OperandTest { input: "V18", output: "V18" },
    OperandTest { input: "V19", output: "V19" }, OperandTest { input: "V20", output: "V20" },
    OperandTest { input: "V21", output: "V21" }, OperandTest { input: "V22", output: "V22" },
    OperandTest { input: "V23", output: "V23" }, OperandTest { input: "V24", output: "V24" },
    OperandTest { input: "V25", output: "V25" }, OperandTest { input: "V26", output: "V26" },
    OperandTest { input: "V27", output: "V27" }, OperandTest { input: "V28", output: "V28" },
    OperandTest { input: "V29", output: "V29" }, OperandTest { input: "V30", output: "V30" },
    OperandTest { input: "V31", output: "V31" }, OperandTest { input: "F14", output: "F14" },
    OperandTest { input: "F15", output: "F15" }, OperandTest { input: "F16", output: "F16" },
    OperandTest { input: "F17", output: "F17" }, OperandTest { input: "F18", output: "F18" },
    OperandTest { input: "F19", output: "F19" }, OperandTest { input: "F20", output: "F20" },
    OperandTest { input: "F21", output: "F21" }, OperandTest { input: "F22", output: "F22" },
    OperandTest { input: "F23", output: "F23" }, OperandTest { input: "F24", output: "F24" },
    OperandTest { input: "F25", output: "F25" }, OperandTest { input: "F26", output: "F26" },
    OperandTest { input: "F27", output: "F27" }, OperandTest { input: "F28", output: "F28" },
    OperandTest { input: "F29", output: "F29" }, OperandTest { input: "F30", output: "F30" },
    OperandTest { input: "F31", output: "F31" }, OperandTest { input: "LR", output: "LR" },
    OperandTest { input: "R0", output: "R0" }, OperandTest { input: "R1", output: "R1" },
    OperandTest { input: "R11", output: "R11" }, OperandTest { input: "R12", output: "R12" },
    OperandTest { input: "R13", output: "R13" }, OperandTest { input: "R14", output: "R14" },
    OperandTest { input: "R15", output: "R15" }, OperandTest { input: "R16", output: "R16" },
    OperandTest { input: "R17", output: "R17" }, OperandTest { input: "R18", output: "R18" },
    OperandTest { input: "R19", output: "R19" }, OperandTest { input: "R2", output: "R2" },
    OperandTest { input: "R20", output: "R20" }, OperandTest { input: "R21", output: "R21" },
    OperandTest { input: "R22", output: "R22" }, OperandTest { input: "R23", output: "R23" },
    OperandTest { input: "R24", output: "R24" }, OperandTest { input: "R25", output: "R25" },
    OperandTest { input: "R26", output: "R26" }, OperandTest { input: "R27", output: "R27" },
    OperandTest { input: "R28", output: "R28" }, OperandTest { input: "R29", output: "R29" },
    OperandTest { input: "R3", output: "R3" }, OperandTest { input: "R31", output: "R31" },
    OperandTest { input: "R4", output: "R4" }, OperandTest { input: "R5", output: "R5" },
    OperandTest { input: "R6", output: "R6" }, OperandTest { input: "R7", output: "R7" },
    OperandTest { input: "R8", output: "R8" }, OperandTest { input: "R9", output: "R9" },
    OperandTest { input: "SPR(269)", output: "SPR(269)" },
    OperandTest { input: "a(FP)", output: "a(FP)" }, OperandTest { input: "g", output: "g" },
    OperandTest { input: "ret+8(FP)", output: "ret+8(FP)" },
    OperandTest { input: "runtime·abort(SB)", output: "runtime.abort(SB)" },
    OperandTest { input: "·AddUint32(SB)", output: "pkg.AddUint32(SB)" },
    OperandTest { input: "·trunc(SB)", output: "pkg.trunc(SB)" },
    OperandTest { input: "[):[o-FP", output: "" }
]

let arm64_operand_tests: [OperandTest] = [
    OperandTest { input: "$0", output: "$0" }, OperandTest { input: "$0.5", output: "$(0.5)" },
    OperandTest { input: "0(R26)", output: "(R26)" },
    OperandTest { input: "0(RSP)", output: "(RSP)" },
    OperandTest { input: "$1", output: "$1" }, OperandTest { input: "$-1", output: "$-1" },
    OperandTest { input: "$1000", output: "$1000" },
    OperandTest { input: "$1000000000", output: "$1000000000" },
    OperandTest { input: "$0x7fff3c000", output: "$34358935552" },
    OperandTest { input: "$1234", output: "$1234" },
    OperandTest { input: "$~15", output: "$-16" }, OperandTest { input: "$16", output: "$16" },
    OperandTest { input: "-16(RSP)", output: "-16(RSP)" },
    OperandTest { input: "16(RSP)", output: "16(RSP)" },
    OperandTest { input: "1(R1)", output: "1(R1)" },
    OperandTest { input: "-1(R4)", output: "-1(R4)" },
    OperandTest { input: "18740(R5)", output: "18740(R5)" },
    OperandTest { input: "$2", output: "$2" },
    OperandTest { input: "$-24(R4)", output: "$-24(R4)" },
    OperandTest { input: "-24(RSP)", output: "-24(RSP)" },
    OperandTest { input: "$24(RSP)", output: "$24(RSP)" },
    OperandTest { input: "-32(RSP)", output: "-32(RSP)" },
    OperandTest { input: "$48", output: "$48" },
    OperandTest { input: "$(-64*1024)(R7)", output: "$-65536(R7)" },
    OperandTest { input: "$(8-1)", output: "$7" },
    OperandTest { input: "a+0(FP)", output: "a(FP)" },
    OperandTest { input: "a1+8(FP)", output: "a1+8(FP)" },
    OperandTest { input: "·AddInt32(SB)", output: "pkg.AddInt32(SB)" },
    OperandTest { input: "runtime·divWVW(SB)", output: "runtime.divWVW(SB)" },
    OperandTest { input: "$argframe+0(FP)", output: "$argframe(FP)" },
    OperandTest { input: "$asmcgocall<>(SB)", output: "$asmcgocall<>(SB)" },
    OperandTest { input: "EQ", output: "EQ" }, OperandTest { input: "F29", output: "F29" },
    OperandTest { input: "F3", output: "F3" }, OperandTest { input: "F30", output: "F30" },
    OperandTest { input: "g", output: "g" }, OperandTest { input: "LR", output: "R30" },
    OperandTest { input: "(LR)", output: "(R30)" }, OperandTest { input: "R0", output: "R0" },
    OperandTest { input: "R10", output: "R10" }, OperandTest { input: "R11", output: "R11" },
    OperandTest { input: "R18_PLATFORM", output: "R18" },
    OperandTest { input: "$4503601774854144.0", output: "$(4503601774854144.0)" },
    OperandTest { input: "$runtime·badsystemstack(SB)", output: "$runtime.badsystemstack(SB)" },
    OperandTest { input: "ZR", output: "ZR" }, OperandTest { input: "(ZR)", output: "(ZR)" },
    OperandTest { input: "(R29, RSP)", output: "(R29, RSP)" },
    OperandTest { input: "[):[o-FP", output: "" }
]

let mips64_operand_tests: [OperandTest] = [
    OperandTest { input: "$((1<<63)-1)", output: "$9223372036854775807" },
    OperandTest { input: "$(-64*1024)", output: "$-65536" },
    OperandTest { input: "$(1024 * 8)", output: "$8192" },
    OperandTest { input: "$-1", output: "$-1" },
    OperandTest { input: "$-24(R4)", output: "$-24(R4)" },
    OperandTest { input: "$0", output: "$0" },
    OperandTest { input: "$0(R1)", output: "$(R1)" },
    OperandTest { input: "$0.5", output: "$(0.5)" },
    OperandTest { input: "$0x7000", output: "$28672" },
    OperandTest { input: "$0x88888eef", output: "$2290650863" },
    OperandTest { input: "$1", output: "$1" },
    OperandTest { input: "$_main<>(SB)", output: "$_main<>(SB)" },
    OperandTest { input: "$argframe(FP)", output: "$argframe(FP)" },
    OperandTest { input: "$~3", output: "$-4" },
    OperandTest { input: "(-288-3*8)(R1)", output: "-312(R1)" },
    OperandTest { input: "(16)(R7)", output: "16(R7)" },
    OperandTest { input: "(8)(g)", output: "8(g)" },
    OperandTest { input: "(R0)", output: "(R0)" },
    OperandTest { input: "(R3)", output: "(R3)" },
    OperandTest { input: "(R4)", output: "(R4)" },
    OperandTest { input: "(R5)", output: "(R5)" },
    OperandTest { input: "-1(R4)", output: "-1(R4)" },
    OperandTest { input: "-1(R5)", output: "-1(R5)" },
    OperandTest { input: "6(PC)", output: "6(PC)" },
    OperandTest { input: "F14", output: "F14" }, OperandTest { input: "F15", output: "F15" },
    OperandTest { input: "F16", output: "F16" }, OperandTest { input: "F17", output: "F17" },
    OperandTest { input: "F18", output: "F18" }, OperandTest { input: "F19", output: "F19" },
    OperandTest { input: "F20", output: "F20" }, OperandTest { input: "F21", output: "F21" },
    OperandTest { input: "F22", output: "F22" }, OperandTest { input: "F23", output: "F23" },
    OperandTest { input: "F24", output: "F24" }, OperandTest { input: "F25", output: "F25" },
    OperandTest { input: "F26", output: "F26" }, OperandTest { input: "F27", output: "F27" },
    OperandTest { input: "F28", output: "F28" }, OperandTest { input: "F29", output: "F29" },
    OperandTest { input: "F30", output: "F30" }, OperandTest { input: "F31", output: "F31" },
    OperandTest { input: "R0", output: "R0" }, OperandTest { input: "R1", output: "R1" },
    OperandTest { input: "R11", output: "R11" }, OperandTest { input: "R12", output: "R12" },
    OperandTest { input: "R13", output: "R13" }, OperandTest { input: "R14", output: "R14" },
    OperandTest { input: "R15", output: "R15" }, OperandTest { input: "R16", output: "R16" },
    OperandTest { input: "R17", output: "R17" }, OperandTest { input: "R18", output: "R18" },
    OperandTest { input: "R19", output: "R19" }, OperandTest { input: "R2", output: "R2" },
    OperandTest { input: "R20", output: "R20" }, OperandTest { input: "R21", output: "R21" },
    OperandTest { input: "R22", output: "R22" }, OperandTest { input: "R23", output: "R23" },
    OperandTest { input: "R24", output: "R24" }, OperandTest { input: "R25", output: "R25" },
    OperandTest { input: "R26", output: "R26" }, OperandTest { input: "R27", output: "R27" },
    OperandTest { input: "R29", output: "R29" }, OperandTest { input: "R3", output: "R3" },
    OperandTest { input: "R31", output: "R31" }, OperandTest { input: "R4", output: "R4" },
    OperandTest { input: "R5", output: "R5" }, OperandTest { input: "R6", output: "R6" },
    OperandTest { input: "R7", output: "R7" }, OperandTest { input: "R8", output: "R8" },
    OperandTest { input: "R9", output: "R9" }, OperandTest { input: "LO", output: "LO" },
    OperandTest { input: "a(FP)", output: "a(FP)" }, OperandTest { input: "g", output: "g" },
    OperandTest { input: "RSB", output: "R28" },
    OperandTest { input: "ret+8(FP)", output: "ret+8(FP)" },
    OperandTest { input: "runtime·abort(SB)", output: "runtime.abort(SB)" },
    OperandTest { input: "·AddUint32(SB)", output: "pkg.AddUint32(SB)" },
    OperandTest { input: "·trunc(SB)", output: "pkg.trunc(SB)" },
    OperandTest { input: "[):[o-FP", output: "" }
]

let mips_operand_tests: [OperandTest] = [
    OperandTest { input: "$((1<<63)-1)", output: "$9223372036854775807" },
    OperandTest { input: "$(-64*1024)", output: "$-65536" },
    OperandTest { input: "$(1024 * 8)", output: "$8192" },
    OperandTest { input: "$-1", output: "$-1" },
    OperandTest { input: "$-24(R4)", output: "$-24(R4)" },
    OperandTest { input: "$0", output: "$0" },
    OperandTest { input: "$0(R1)", output: "$(R1)" },
    OperandTest { input: "$0.5", output: "$(0.5)" },
    OperandTest { input: "$0x7000", output: "$28672" },
    OperandTest { input: "$0x88888eef", output: "$2290650863" },
    OperandTest { input: "$1", output: "$1" },
    OperandTest { input: "$_main<>(SB)", output: "$_main<>(SB)" },
    OperandTest { input: "$argframe(FP)", output: "$argframe(FP)" },
    OperandTest { input: "$~3", output: "$-4" },
    OperandTest { input: "(-288-3*8)(R1)", output: "-312(R1)" },
    OperandTest { input: "(16)(R7)", output: "16(R7)" },
    OperandTest { input: "(8)(g)", output: "8(g)" },
    OperandTest { input: "(R0)", output: "(R0)" },
    OperandTest { input: "(R3)", output: "(R3)" },
    OperandTest { input: "(R4)", output: "(R4)" },
    OperandTest { input: "(R5)", output: "(R5)" },
    OperandTest { input: "-1(R4)", output: "-1(R4)" },
    OperandTest { input: "-1(R5)", output: "-1(R5)" },
    OperandTest { input: "6(PC)", output: "6(PC)" },
    OperandTest { input: "F14", output: "F14" }, OperandTest { input: "F15", output: "F15" },
    OperandTest { input: "F16", output: "F16" }, OperandTest { input: "F17", output: "F17" },
    OperandTest { input: "F18", output: "F18" }, OperandTest { input: "F19", output: "F19" },
    OperandTest { input: "F20", output: "F20" }, OperandTest { input: "F21", output: "F21" },
    OperandTest { input: "F22", output: "F22" }, OperandTest { input: "F23", output: "F23" },
    OperandTest { input: "F24", output: "F24" }, OperandTest { input: "F25", output: "F25" },
    OperandTest { input: "F26", output: "F26" }, OperandTest { input: "F27", output: "F27" },
    OperandTest { input: "F28", output: "F28" }, OperandTest { input: "F29", output: "F29" },
    OperandTest { input: "F30", output: "F30" }, OperandTest { input: "F31", output: "F31" },
    OperandTest { input: "R0", output: "R0" }, OperandTest { input: "R1", output: "R1" },
    OperandTest { input: "R11", output: "R11" }, OperandTest { input: "R12", output: "R12" },
    OperandTest { input: "R13", output: "R13" }, OperandTest { input: "R14", output: "R14" },
    OperandTest { input: "R15", output: "R15" }, OperandTest { input: "R16", output: "R16" },
    OperandTest { input: "R17", output: "R17" }, OperandTest { input: "R18", output: "R18" },
    OperandTest { input: "R19", output: "R19" }, OperandTest { input: "R2", output: "R2" },
    OperandTest { input: "R20", output: "R20" }, OperandTest { input: "R21", output: "R21" },
    OperandTest { input: "R22", output: "R22" }, OperandTest { input: "R23", output: "R23" },
    OperandTest { input: "R24", output: "R24" }, OperandTest { input: "R25", output: "R25" },
    OperandTest { input: "R26", output: "R26" }, OperandTest { input: "R27", output: "R27" },
    OperandTest { input: "R28", output: "R28" }, OperandTest { input: "R29", output: "R29" },
    OperandTest { input: "R3", output: "R3" }, OperandTest { input: "R31", output: "R31" },
    OperandTest { input: "R4", output: "R4" }, OperandTest { input: "R5", output: "R5" },
    OperandTest { input: "R6", output: "R6" }, OperandTest { input: "R7", output: "R7" },
    OperandTest { input: "R8", output: "R8" }, OperandTest { input: "R9", output: "R9" },
    OperandTest { input: "LO", output: "LO" }, OperandTest { input: "a(FP)", output: "a(FP)" },
    OperandTest { input: "g", output: "g" },
    OperandTest { input: "ret+8(FP)", output: "ret+8(FP)" },
    OperandTest { input: "runtime·abort(SB)", output: "runtime.abort(SB)" },
    OperandTest { input: "·AddUint32(SB)", output: "pkg.AddUint32(SB)" },
    OperandTest { input: "·trunc(SB)", output: "pkg.trunc(SB)" },
    OperandTest { input: "[):[o-FP", output: "" }
]

let loong64_operand_tests: [OperandTest] = [
    OperandTest { input: "$((1<<63)-1)", output: "$9223372036854775807" },
    OperandTest { input: "$(-64*1024)", output: "$-65536" },
    OperandTest { input: "$(1024 * 8)", output: "$8192" },
    OperandTest { input: "$-1", output: "$-1" },
    OperandTest { input: "$-24(R4)", output: "$-24(R4)" },
    OperandTest { input: "$0", output: "$0" },
    OperandTest { input: "$0(R1)", output: "$(R1)" },
    OperandTest { input: "$0.5", output: "$(0.5)" },
    OperandTest { input: "$0x7000", output: "$28672" },
    OperandTest { input: "$0x88888eef", output: "$2290650863" },
    OperandTest { input: "$1", output: "$1" },
    OperandTest { input: "$_main<>(SB)", output: "$_main<>(SB)" },
    OperandTest { input: "$argframe(FP)", output: "$argframe(FP)" },
    OperandTest { input: "$~3", output: "$-4" },
    OperandTest { input: "(-288-3*8)(R1)", output: "-312(R1)" },
    OperandTest { input: "(16)(R7)", output: "16(R7)" },
    OperandTest { input: "(8)(g)", output: "8(g)" },
    OperandTest { input: "(R0)", output: "(R0)" },
    OperandTest { input: "(R3)", output: "(R3)" },
    OperandTest { input: "(R4)", output: "(R4)" },
    OperandTest { input: "(R5)", output: "(R5)" },
    OperandTest { input: "-1(R4)", output: "-1(R4)" },
    OperandTest { input: "-1(R5)", output: "-1(R5)" },
    OperandTest { input: "6(PC)", output: "6(PC)" },
    OperandTest { input: "F14", output: "F14" }, OperandTest { input: "F15", output: "F15" },
    OperandTest { input: "F16", output: "F16" }, OperandTest { input: "F17", output: "F17" },
    OperandTest { input: "F18", output: "F18" }, OperandTest { input: "F19", output: "F19" },
    OperandTest { input: "F20", output: "F20" }, OperandTest { input: "F21", output: "F21" },
    OperandTest { input: "F22", output: "F22" }, OperandTest { input: "F23", output: "F23" },
    OperandTest { input: "F24", output: "F24" }, OperandTest { input: "F25", output: "F25" },
    OperandTest { input: "F26", output: "F26" }, OperandTest { input: "F27", output: "F27" },
    OperandTest { input: "F28", output: "F28" }, OperandTest { input: "F29", output: "F29" },
    OperandTest { input: "F30", output: "F30" }, OperandTest { input: "F31", output: "F31" },
    OperandTest { input: "R0", output: "R0" }, OperandTest { input: "R1", output: "R1" },
    OperandTest { input: "R11", output: "R11" }, OperandTest { input: "R12", output: "R12" },
    OperandTest { input: "R13", output: "R13" }, OperandTest { input: "R14", output: "R14" },
    OperandTest { input: "R15", output: "R15" }, OperandTest { input: "R16", output: "R16" },
    OperandTest { input: "R17", output: "R17" }, OperandTest { input: "R18", output: "R18" },
    OperandTest { input: "R19", output: "R19" }, OperandTest { input: "R2", output: "R2" },
    OperandTest { input: "R20", output: "R20" }, OperandTest { input: "R21", output: "R21" },
    OperandTest { input: "R23", output: "R23" }, OperandTest { input: "R24", output: "R24" },
    OperandTest { input: "R25", output: "R25" }, OperandTest { input: "R26", output: "R26" },
    OperandTest { input: "R27", output: "R27" }, OperandTest { input: "R28", output: "R28" },
    OperandTest { input: "R29", output: "R29" }, OperandTest { input: "R3", output: "R3" },
    OperandTest { input: "R30", output: "R30" }, OperandTest { input: "R31", output: "R31" },
    OperandTest { input: "R4", output: "R4" }, OperandTest { input: "R5", output: "R5" },
    OperandTest { input: "R6", output: "R6" }, OperandTest { input: "R7", output: "R7" },
    OperandTest { input: "R8", output: "R8" }, OperandTest { input: "R9", output: "R9" },
    OperandTest { input: "a(FP)", output: "a(FP)" }, OperandTest { input: "g", output: "g" },
    OperandTest { input: "ret+8(FP)", output: "ret+8(FP)" },
    OperandTest { input: "runtime·abort(SB)", output: "runtime.abort(SB)" },
    OperandTest { input: "·AddUint32(SB)", output: "pkg.AddUint32(SB)" },
    OperandTest { input: "·trunc(SB)", output: "pkg.trunc(SB)" },
    OperandTest { input: "[):[o-FP", output: "" }
]

let s390x_operand_tests: [OperandTest] = [
    OperandTest { input: "$((1<<63)-1)", output: "$9223372036854775807" },
    OperandTest { input: "$(-64*1024)", output: "$-65536" },
    OperandTest { input: "$(1024 * 8)", output: "$8192" },
    OperandTest { input: "$-1", output: "$-1" },
    OperandTest { input: "$-24(R4)", output: "$-24(R4)" },
    OperandTest { input: "$0", output: "$0" },
    OperandTest { input: "$0(R1)", output: "$(R1)" },
    OperandTest { input: "$0.5", output: "$(0.5)" },
    OperandTest { input: "$0x7000", output: "$28672" },
    OperandTest { input: "$0x88888eef", output: "$2290650863" },
    OperandTest { input: "$1", output: "$1" },
    OperandTest { input: "$_main<>(SB)", output: "$_main<>(SB)" },
    OperandTest { input: "$argframe(FP)", output: "$argframe(FP)" },
    OperandTest { input: "$~3", output: "$-4" },
    OperandTest { input: "(-288-3*8)(R1)", output: "-312(R1)" },
    OperandTest { input: "(16)(R7)", output: "16(R7)" },
    OperandTest { input: "(8)(g)", output: "8(g)" },
    OperandTest { input: "(R0)", output: "(R0)" },
    OperandTest { input: "(R3)", output: "(R3)" },
    OperandTest { input: "(R4)", output: "(R4)" },
    OperandTest { input: "(R5)", output: "(R5)" },
    OperandTest { input: "-1(R4)", output: "-1(R4)" },
    OperandTest { input: "-1(R5)", output: "-1(R5)" },
    OperandTest { input: "6(PC)", output: "6(PC)" }, OperandTest { input: "R0", output: "R0" },
    OperandTest { input: "R1", output: "R1" }, OperandTest { input: "R2", output: "R2" },
    OperandTest { input: "R3", output: "R3" }, OperandTest { input: "R4", output: "R4" },
    OperandTest { input: "R5", output: "R5" }, OperandTest { input: "R6", output: "R6" },
    OperandTest { input: "R7", output: "R7" }, OperandTest { input: "R8", output: "R8" },
    OperandTest { input: "R9", output: "R9" }, OperandTest { input: "R10", output: "R10" },
    OperandTest { input: "R11", output: "R11" }, OperandTest { input: "R12", output: "R12" },
    OperandTest { input: "R14", output: "R14" }, OperandTest { input: "R15", output: "R15" },
    OperandTest { input: "F0", output: "F0" }, OperandTest { input: "F1", output: "F1" },
    OperandTest { input: "F2", output: "F2" }, OperandTest { input: "F3", output: "F3" },
    OperandTest { input: "F4", output: "F4" }, OperandTest { input: "F5", output: "F5" },
    OperandTest { input: "F6", output: "F6" }, OperandTest { input: "F7", output: "F7" },
    OperandTest { input: "F8", output: "F8" }, OperandTest { input: "F9", output: "F9" },
    OperandTest { input: "F10", output: "F10" }, OperandTest { input: "F11", output: "F11" },
    OperandTest { input: "F12", output: "F12" }, OperandTest { input: "F13", output: "F13" },
    OperandTest { input: "F14", output: "F14" }, OperandTest { input: "F15", output: "F15" },
    OperandTest { input: "V0", output: "V0" }, OperandTest { input: "V1", output: "V1" },
    OperandTest { input: "V2", output: "V2" }, OperandTest { input: "V3", output: "V3" },
    OperandTest { input: "V4", output: "V4" }, OperandTest { input: "V5", output: "V5" },
    OperandTest { input: "V6", output: "V6" }, OperandTest { input: "V7", output: "V7" },
    OperandTest { input: "V8", output: "V8" }, OperandTest { input: "V9", output: "V9" },
    OperandTest { input: "V10", output: "V10" }, OperandTest { input: "V11", output: "V11" },
    OperandTest { input: "V12", output: "V12" }, OperandTest { input: "V13", output: "V13" },
    OperandTest { input: "V14", output: "V14" }, OperandTest { input: "V15", output: "V15" },
    OperandTest { input: "V16", output: "V16" }, OperandTest { input: "V17", output: "V17" },
    OperandTest { input: "V18", output: "V18" }, OperandTest { input: "V19", output: "V19" },
    OperandTest { input: "V20", output: "V20" }, OperandTest { input: "V21", output: "V21" },
    OperandTest { input: "V22", output: "V22" }, OperandTest { input: "V23", output: "V23" },
    OperandTest { input: "V24", output: "V24" }, OperandTest { input: "V25", output: "V25" },
    OperandTest { input: "V26", output: "V26" }, OperandTest { input: "V27", output: "V27" },
    OperandTest { input: "V28", output: "V28" }, OperandTest { input: "V29", output: "V29" },
    OperandTest { input: "V30", output: "V30" }, OperandTest { input: "V31", output: "V31" },
    OperandTest { input: "a(FP)", output: "a(FP)" }, OperandTest { input: "g", output: "g" },
    OperandTest { input: "ret+8(FP)", output: "ret+8(FP)" },
    OperandTest { input: "runtime·abort(SB)", output: "runtime.abort(SB)" },
    OperandTest { input: "·AddUint32(SB)", output: "pkg.AddUint32(SB)" },
    OperandTest { input: "·trunc(SB)", output: "pkg.trunc(SB)" },
    OperandTest { input: "[):[o-FP", output: "" }
]

// Copyright 2014 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// Translated from go1.27.5 src/cmd/objdump/objdump_test.go
module main

import cmd.internal.hash
import flag
import fmt
import internal.platform
import internal.testenv
import os
import path.filepath
import runtime
import strings
import testing

// test_main executes the test binary as the objdump command if
// GO_OBJDUMPTEST_IS_OBJDUMP is set, and runs the test otherwise.
export function test_main(mutable m: &testing::M) {
    if os::getenv("GO_OBJDUMPTEST_IS_OBJDUMP") != "" {
        main()
        os::exit(0)
    }
    os::setenv("GO_OBJDUMPTEST_IS_OBJDUMP", "1")
    os::exit(m.run())
}

let x86_need = ["JMP main.main(SB)", "CALL main.Println(SB)", "RET"]

let amd64_gnu_need = ["jmp", "callq", "cmpb"]

let i386_gnu_need = ["jmp", "call", "cmp"]

let arm_need = ["B main.main(SB)", "BL main.Println(SB)", "RET"]

let arm64_need = ["JMP main.main(SB)", "CALL main.Println(SB)", "RET"]

let arm_gnu_need = ["ldr", "bl", "cmp"]

let loong64_need = ["JMP main.main(SB)", "CALL main.Println(SB)", "RET"]

let loong64_gnu_need = ["ld.b", "bl", "beq"]

let ppc_need = ["BR main.main(SB)", "CALL main.Println(SB)", "RET"]

let ppc_pie_need = ["BR", "CALL", "RET"]

let ppc_gnu_need = ["mflr", "lbz", "beq"]

let s390x_gnu_need = ["brasl", "j", "clije"]

function must_have_disasm(mutable t: &testing::T) {
    when runtime::GOARCH is {
        "mips" | "mipsle" | "mips64" | "mips64le" => {
            t.common.skipf("skipping on %s, issue 12559", runtime::GOARCH)
        }
    }
}

let target = flag::string("target", "", "test disassembly of `goos/goarch` binary")

function test_disasm_inner(mutable t: &testing::T, srcfname: string, print_code: boolean, print_gnu_asm: boolean, flags: [string]...) {
    must_have_disasm(t)
    let mutable goarch = runtime::GOARCH
    if *target != "" {
        let f = strings::split(*target, "/")
        if f.length() != 2 {
            t.common.fatalf("-target argument must be goos/goarch")
        }
        defer os::setenv("GOOS", os::getenv("GOOS"))
        defer os::setenv("GOARCH", os::getenv("GOARCH"))
        os::setenv("GOOS", f[0])
        os::setenv("GOARCH", f[1])
        goarch = f[1]
    }
    let hash = hash::sum32(fmt::sprintf("%v-%v-%v-%v", srcfname, flags, print_code, print_gnu_asm) as [byte])
    let tmp = t.common.temp_dir()
    let hello = filepath::join(tmp, fmt::sprintf("hello-%x.exe", hash[..<16]))
    let mutable args = ["build", "-o", hello]
    args = args.extend(flags)
    args = args.appending(srcfname)
    let mutable cmd = testenv::command(t, testenv::go_tool_path(t), args...)
    cmd.dir = "testdata"
    t.common.logf("Running %v", cmd.args)
    let (mutable out, mutable err) = cmd.combined_output()
    if err != nil {
        t.common.fatalf("go build %s: %v\n%s", srcfname, err, out)
    }
    let mutable need = ["TEXT main.main(SB)"]
    if print_code {
        need = need.appending("\tPrintln(\"hello, world\")")
    } else {
        need = need.appending(srcfname + ":6")
    }
    when goarch is {
        "amd64" | "386" => {
            need = need.extend(x86_need)
        }
        "arm" => {
            need = need.extend(arm_need)
        }
        "arm64" => {
            need = need.extend(arm64_need)
        }
        "loong64" => {
            need = need.extend(loong64_need)
        }
        "ppc64" | "ppc64le" => {
            let mutable pie: boolean = false
            for flag in flags {
                if flag == "-buildmode=pie" {
                    pie = true
                    break
                }
            }
            if pie {
                need = need.extend(ppc_pie_need)
            } else {
                need = need.extend(ppc_need)
            }
        }
    }
    if print_gnu_asm {
        when goarch is {
            "amd64" => {
                need = need.extend(amd64_gnu_need)
            }
            "386" => {
                need = need.extend(i386_gnu_need)
            }
            "arm" | "arm64" => {
                need = need.extend(arm_gnu_need)
            }
            "loong64" => {
                need = need.extend(loong64_gnu_need)
            }
            "ppc64" | "ppc64le" => {
                need = need.extend(ppc_gnu_need)
            }
            "s390x" => {
                need = need.extend(s390x_gnu_need)
            }
        }
    }
    args = ["-s", "main.main", hello]
    if print_code {
        args = ["-S"].extend(args)
    }
    if print_gnu_asm {
        args = ["-gnu"].extend(args)
    }
    cmd = testenv::command(t, testenv::executable(t), args...)
    cmd.dir = "testdata"
    (out, err) = cmd.combined_output()
    t.common.logf("Running %v", cmd.args)
    if err != nil {
        let exename = srcfname[..<srcfname.length() - filepath::ext(srcfname).length()] + ".exe"
        t.common.fatalf("objdump %q: %v\n%s", exename, err, out)
    }
    let text = out as string
    let mutable ok = true
    for s in need {
        if not strings::contains(text, s) {
            t.common.errorf("disassembly missing '%s'", s)
            ok = false
        }
    }
    if goarch == "386" {
        if strings::contains(text, "(IP)") {
            t.common.errorf("disassembly contains PC-Relative addressing on 386")
            ok = false
        }
    }
    if not ok or testing::verbose() {
        t.common.logf("full disassembly:\n%s", text)
    }
}

function test_go_and_cgo_disasm(mutable t: &testing::T, print_code: boolean, print_gnu_asm: boolean) {
    t.parallel()
    test_disasm_inner(t, "fmthello.go", print_code, print_gnu_asm)
    if testenv::has_cgo() {
        test_disasm_inner(t, "fmthellocgo.go", print_code, print_gnu_asm)
    }
}

export function test_disasm(t: &testing::T) {
    test_go_and_cgo_disasm(t, false, false)
}

export function test_disasm_code(t: &testing::T) {
    test_go_and_cgo_disasm(t, true, false)
}

export function test_disasm_gnu_asm(t: &testing::T) {
    test_go_and_cgo_disasm(t, false, true)
}

export function test_disasm_extld(mutable t: &testing::T) {
    testenv::must_have_cgo(t)
    when runtime::GOOS is {
        "plan9" => {
            t.common.skipf("skipping on %s", runtime::GOOS)
        }
    }
    t.parallel()
    test_disasm_inner(t, "fmthello.go", false, false, "-ldflags=-linkmode=external")
}

export function test_disasm_pie(mutable t: &testing::T) {
    if not platform::build_mode_supported("gc", "pie", runtime::GOOS, runtime::GOARCH) {
        t.common.skipf("skipping on %s/%s, PIE buildmode not supported", runtime::GOOS, runtime::GOARCH)
    }
    if not platform::internal_link_pie_supported(runtime::GOOS, runtime::GOARCH) {
        testenv::must_have_cgo(t)
    }
    t.parallel()
    test_disasm_inner(t, "fmthello.go", false, false, "-buildmode=pie")
}

export function test_disasm_goobj(mutable t: &testing::T) {
    must_have_disasm(t)
    testenv::must_have_go_build(t)
    let tmp = t.common.temp_dir()
    let importcfgfile = filepath::join(tmp, "hello.importcfg")
    testenv::write_importcfg(t, importcfgfile, nil, "testdata/fmthello.go")
    let hello = filepath::join(tmp, "hello.o")
    let mutable args = ["tool", "compile", "-p=main", "-importcfg=" + importcfgfile, "-o", hello]
    args = args.appending("testdata/fmthello.go")
    let (mutable out, mutable err) = testenv::command(t, testenv::go_tool_path(t), args...).combined_output()
    if err != nil {
        t.common.fatalf("go tool compile fmthello.go: %v\n%s", err, out)
    }
    let need = ["main(SB)", "fmthello.go:6"]
    args = ["-s", "main", hello]
    (out, err) = testenv::command(t, testenv::executable(t), args...).combined_output()
    if err != nil {
        t.common.fatalf("objdump fmthello.o: %v\n%s", err, out)
    }
    let text = out as string
    let mutable ok = true
    for s in need {
        if not strings::contains(text, s) {
            t.common.errorf("disassembly missing '%s'", s)
            ok = false
        }
    }
    if runtime::GOARCH == "386" {
        if strings::contains(text, "(IP)") {
            t.common.errorf("disassembly contains PC-Relative addressing on 386")
            ok = false
        }
    }
    if not ok {
        t.common.logf("full disassembly:\n%s", text)
    }
}

export function test_goobj_file_number(mutable t: &testing::T) {
    testenv::must_have_go_build(t)
    must_have_disasm(t)
    t.parallel()
    let tmp = t.common.temp_dir()
    let obj = filepath::join(tmp, "p.a")
    let mutable cmd = testenv::command(t, testenv::go_tool_path(t), "build", "-o", obj)
    cmd.dir = filepath::join("testdata/testfilenum")
    let (mutable out, mutable err) = cmd.combined_output()
    if err != nil {
        t.common.fatalf("build failed: %v\n%s", err, out)
    }
    cmd = testenv::command(t, testenv::executable(t), obj)
    (out, err) = cmd.combined_output()
    if err != nil {
        t.common.fatalf("objdump failed: %v\n%s", err, out)
    }
    let text = out as string
    for s in ["a.go", "b.go", "c.go"] {
        if not strings::contains(text, s) {
            t.common.errorf("output missing '%s'", s)
        }
    }
    if t.common.failed() {
        t.common.logf("output:\n%s", text)
    }
}

export function test_go_obj_other_version(mutable t: &testing::T) {
    t.parallel()
    let obj = filepath::join("testdata", "go116.o")
    let mutable cmd = testenv::command(t, testenv::executable(t), obj)
    let (out, err) = cmd.combined_output()
    if err == nil {
        t.common.fatalf("objdump go116.o succeeded unexpectedly")
    }
    if not strings::contains(out as string, "go object of a different version") {
        t.common.errorf("unexpected error message:\n%s", out)
    }
}

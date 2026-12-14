// Copyright 2023 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// Translated from go1.27.5 src/cmd/internal/obj/loong64/asm_test.go
module loong64

import bytes
import fmt
import internal.testenv
import os
import path.filepath
import regexp
import runtime
import testing

const GEN_BUF_SIZE = 1024 * 1024 * 32

// test_large_branch generates a large function with a very far conditional
// branch, in order to ensure that it assembles successfully.
export function test_large_branch(mutable t: &testing::T) {
    if testing::short() {
        t.common.skip("Skipping test in short mode")
    }
    testenv::must_have_go_build(t)
    let dir = t.common.temp_dir()
    let mutable buf = bytes::new_buffer(([byte])::with_capacity(GEN_BUF_SIZE))
    gen_large_branch(buf)
    let tmpfile = filepath::join(dir, "x.s")
    {
        let err = os::write_file(tmpfile, buf.bytes(), 0o644)
        if err != nil {
            t.common.fatalf("Failed to write file: %v", err)
        }
    }
    let mutable cmd = testenv::command(t, testenv::go_tool_path(t), "tool", "asm", "-o", filepath::join(dir, "x.o"), tmpfile)
    cmd.env = os::environ().appending_all(["GOARCH=loong64", "GOOS=linux"])
    let (out, err) = cmd.combined_output()
    if err != nil {
        t.common.errorf("Build failed: %v, output: %s", err, out)
    }
}

function gen_large_branch(buf: &bytes::Buffer) {
    let gen_size1 = (1 << 16) + 16
    let gen_size2 = (1 << 21) + 16
    fmt::fprintln(buf, "TEXT f(SB),0,$0-0")
    fmt::fprintln(buf, "BEQ R5, R6, label18")
    fmt::fprintln(buf, "BNE R5, R6, label18")
    fmt::fprintln(buf, "BGE R5, R6, label18")
    fmt::fprintln(buf, "BGEU R5, R6, label18")
    fmt::fprintln(buf, "BLTU R5, R6, label18")
    fmt::fprintln(buf, "BLEZ R5, label18")
    fmt::fprintln(buf, "BGEZ R5, label18")
    fmt::fprintln(buf, "BLTZ R5, label18")
    fmt::fprintln(buf, "BGTZ R5, label18")
    fmt::fprintln(buf, "BFPT label23")
    fmt::fprintln(buf, "BFPF label23")
    fmt::fprintln(buf, "BEQ R5, label23")
    fmt::fprintln(buf, "BNE R5, label23")
    {
        let mutable i = 0
        while i <= gen_size1 {
            fmt::fprintln(buf, "ADDV $0, R0, R0")
            i += 1
        }
    }
    fmt::fprintln(buf, "label18:")
    {
        let mutable i = 0
        while i <= gen_size2 - gen_size1 {
            fmt::fprintln(buf, "ADDV $0, R0, R0")
            i += 1
        }
    }
    fmt::fprintln(buf, "label23:")
    fmt::fprintln(buf, "ADDV $0, R0, R0")
    fmt::fprintln(buf, "RET")
}

// test_pcalign verifies the correctness of the PCALIGN by checking if the
// code can be aligned to the alignment value.
export function test_pcalign(mutable t: &testing::T) {
    testenv::must_have_go_build(t)
    let dir = t.common.temp_dir()
    let tmpfile = filepath::join(dir, "testpcalign.s")
    let tmpout = filepath::join(dir, "testpcalign.o")
    let code1 = "TEXT ·foo(SB),$0-0\nMOVW $0, R0\nPCALIGN $8\nADDV $8, R0\nRET\n" as [byte]
    let code2 = "TEXT ·foo(SB),$0-0\nMOVW $0, R0\nPCALIGN $16\nADDV $16, R0\nRET\n" as [byte]
    let code3 = "TEXT ·foo(SB),$0-0\nMOVW $0, R0\nPCALIGN $32\nADDV $32, R0\nRET\n" as [byte]
    let out1 = "0x0008\\s00008\\s\\(.*\\)\\s*ADDV\\s\\$8,\\sR0"
    let out2 = "0x0010\\s00016\\s\\(.*\\)\\s*ADDV\\s\\$16,\\sR0"
    let out3 = "0x0020\\s00032\\s\\(.*\\)\\s*ADDV\\s\\$32,\\sR0"
    let test_cases: [struct { name: string, source: [byte], want: string }] = [struct { name: string, source: [byte], want: string } { name: "pcalign8", source: code1, want: out1 }, struct { name: string, source: [byte], want: string } { name: "pcalign16", source: code2, want: out2 }, struct { name: string, source: [byte], want: string } { name: "pcalign32", source: code3, want: out3 }]
    for test in test_cases {
        {
            let err = os::write_file(tmpfile, test.source, 0o644)
            if err != nil {
                t.common.fatal(err)
            }
        }
        let mutable cmd = testenv::command(t, testenv::go_tool_path(t), "tool", "asm", "-S", "-o", tmpout, tmpfile)
        cmd.env = os::environ().appending_all(["GOARCH=loong64", "GOOS=linux"])
        let (out, mutable err) = cmd.combined_output()
        if err != nil {
            t.common.errorf("The %s build failed: %v, output: %s", test.name, err, out)
            continue
        }
        let mutable matched: boolean = false
        (matched, err) = regexp::match_string(test.want, out as string)
        if err != nil {
            t.common.fatal(err)
        }
        if not matched {
            t.common.errorf("The %s testing failed!\ninput: %s\noutput: %s\n", test.name, test.source, out)
        }
    }
}

export function test_no_ret(mutable t: &testing::T) {
    let dir = t.common.temp_dir()
    let tmpfile = filepath::join(dir, "testnoret.s")
    let tmpout = filepath::join(dir, "testnoret.o")
    {
        let err = os::write_file(tmpfile, "TEXT ·foo(SB),$0-0\nNOP\n" as [byte], 0o644)
        if err != nil {
            t.common.fatal(err)
        }
    }
    let mutable cmd = testenv::command(t, testenv::go_tool_path(t), "tool", "asm", "-o", tmpout, tmpfile)
    cmd.env = os::environ().appending_all(["GOARCH=loong64", "GOOS=linux"])
    {
        let (out, err) = cmd.combined_output()
        if err != nil {
            t.common.errorf("%v\n%s", err, out)
        }
    }
}

export function test_large_call(mutable t: &testing::T) {
    if testing::short() {
        t.common.skip("Skipping test in short mode")
    }
    if runtime::GOARCH != "loong64" {
        t.common.skip("Require loong64 to run")
    }
    testenv::must_have_go_build(t)
    let dir = t.common.temp_dir()
    {
        let err = os::write_file(filepath::join(dir, "go.mod"), "module largecall" as [byte], 0o644)
        if err != nil {
            t.common.fatalf("Failed to write file: %v\n", err)
        }
    }
    let main = "package main\n\nfunc main() {\n        a()\n}\n\nfunc a()\n"
    {
        let err = os::write_file(filepath::join(dir, "largecall.go"), main as [byte], 0o644)
        if err != nil {
            t.common.fatalf("failed to write main: %v\n", err)
        }
    }
    let mutable buf = bytes::new_buffer(([byte])::with_capacity(7000000))
    gen_large_call(buf)
    {
        let err = os::write_file(filepath::join(dir, "largecall.s"), buf.bytes(), 0o644)
        if err != nil {
            t.common.fatalf("Failed to write file: %v\n", err)
        }
    }
    let mutable cmd = testenv::command(t, testenv::go_tool_path(t), "build")
    cmd.dir = dir
    let (out, err) = cmd.combined_output()
    if err != nil {
        t.common.errorf("Build failed: %v, output: %s", err, out)
    }
}

function gen_large_call(buf: &bytes::Buffer) {
    fmt::fprintln(buf, "TEXT main·a(SB),0,$0-8")
    fmt::fprintln(buf, "CALL b(SB)")
    {
        let mutable i = 0
        while i <= (1 << 26) + 26 {
            fmt::fprintln(buf, "ADDV $0, R0, R0")
            i += 1
        }
    }
    fmt::fprintln(buf, "RET")
    fmt::fprintln(buf, "TEXT b(SB),0,$0-8")
    fmt::fprintln(buf, "ADDV $0, R0, R0")
    fmt::fprintln(buf, "RET")
}

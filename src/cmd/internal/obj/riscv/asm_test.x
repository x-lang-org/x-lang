// Copyright 2019 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// Translated from go1.27.5 src/cmd/internal/obj/riscv/asm_test.go
module riscv

import bytes
import fmt
import internal.testenv
import os
import os.exec
import path.filepath
import regexp
import runtime
import testing

// test_large_branch generates a large function with a very far conditional
// branch, in order to ensure that it assembles correctly. This requires
// inverting the branch and using a jump to reach the target.
export function test_large_branch(mutable t: &testing::T) {
    if testing::short() {
        t.common.skip("Skipping test in short mode")
    }
    testenv::must_have_go_build(t)
    let dir = t.common.temp_dir()
    {
        let err = os::write_file(filepath::join(dir, "go.mod"), "module largecall" as [byte], 0o644)
        if err != nil {
            t.common.fatalf("Failed to write file: %v\n", err)
        }
    }
    let main = "package main\n\nimport \"fmt\"\n\nfunc main() {\n        fmt.Print(x())\n}\n\nfunc x() uint64\n"
    {
        let err = os::write_file(filepath::join(dir, "x.go"), main as [byte], 0o644)
        if err != nil {
            t.common.fatalf("failed to write main: %v\n", err)
        }
    }
    let mutable buf = bytes::new_buffer(([byte])::with_capacity(7000000))
    gen_large_branch(buf)
    let tmpfile = filepath::join(dir, "x.s")
    {
        let err = os::write_file(tmpfile, buf.bytes(), 0o644)
        if err != nil {
            t.common.fatalf("Failed to write file: %v", err)
        }
    }
    let mutable cmd = exec::command(testenv::go_tool_path(t), "tool", "asm", "-o", filepath::join(dir, "x.o"), "-S", tmpfile)
    cmd.env = os::environ().appending_all(["GOARCH=riscv64", "GOOS=linux"])
    let (mutable out, mutable err) = cmd.combined_output()
    if err != nil {
        t.common.errorf("Failed to assemble: %v\n%s", err, out)
    }
    let mutable want = regexp::must_compile("\\sBNEZ\\s.*\\s.*\\n.*\\n.*AUIPC\\s\\$\\d+, X31.*\\n.*JALR\\sX0, \\$\\d+, ?X31")
    if not want.match(out) {
        t.common.error("Missing assembly instructions")
    }
    cmd = testenv::command(t, testenv::go_tool_path(t), "build", "-o", "x.exe", "-ldflags=-linkmode=internal")
    cmd.dir = dir
    cmd.env = os::environ().appending_all(["GOARCH=riscv64", "GOOS=linux"])
    (out, err) = cmd.combined_output()
    if err != nil {
        t.common.errorf("Build failed: %v, output: %s", err, out)
    }
    if runtime::GOARCH == "riscv64" and runtime::GOOS == "linux" {
        cmd = testenv::command(t, filepath::join(dir, "x.exe"))
        (out, err) = cmd.combined_output()
        if err != nil {
            t.common.errorf("Failed to run test binary: %v", err)
        }
        if out as string != "1" {
            t.common.errorf("Got test output %q, want \"2\"", out as string)
        }
    }
}

function gen_large_branch(buf: &bytes::Buffer) {
    fmt::fprintln(buf, "TEXT ·x(SB),0,$0-8")
    fmt::fprintln(buf, "MOV X0, X10")
    fmt::fprintln(buf, "BEQZ X10, label")
    {
        let mutable i = 0
        while i < 1 << 18 {
            fmt::fprintln(buf, "ADD $0, X5, X0")
            i += 1
        }
    }
    fmt::fprintln(buf, "ADD $1, X10, X10")
    fmt::fprintln(buf, "label:")
    fmt::fprintln(buf, "ADD $1, X10, X10")
    fmt::fprintln(buf, "MOV X10, r+0(FP)")
    fmt::fprintln(buf, "RET")
}

// test_large_call generates a large function (>1MB of text) with a call to
// a following function, in order to ensure that it assembles and links
// correctly. This requires the use of AUIPC+JALR instruction sequences,
// which are fixed up by the linker.
export function test_large_call(mutable t: &testing::T) {
    if testing::short() {
        t.common.skip("Skipping test in short mode")
    }
    testenv::must_have_go_build(t)
    let dir = t.common.temp_dir()
    {
        let err = os::write_file(filepath::join(dir, "go.mod"), "module largecall" as [byte], 0o644)
        if err != nil {
            t.common.fatalf("Failed to write file: %v\n", err)
        }
    }
    let main = "package main\n\nimport \"fmt\"\n\nfunc main() {\n        fmt.Print(x())\n}\n\nfunc x() uint64\nfunc y() uint64\n"
    {
        let err = os::write_file(filepath::join(dir, "x.go"), main as [byte], 0o644)
        if err != nil {
            t.common.fatalf("failed to write main: %v\n", err)
        }
    }
    let mutable buf = bytes::new_buffer(([byte])::with_capacity(7000000))
    gen_large_call(buf)
    let tmpfile = filepath::join(dir, "x.s")
    {
        let err = os::write_file(tmpfile, buf.bytes(), 0o644)
        if err != nil {
            t.common.fatalf("Failed to write file: %v\n", err)
        }
    }
    let mutable cmd = exec::command(testenv::go_tool_path(t), "tool", "asm", "-o", filepath::join(dir, "x.o"), "-S", tmpfile)
    cmd.env = os::environ().appending_all(["GOARCH=riscv64", "GOOS=linux"])
    let (mutable out, mutable err) = cmd.combined_output()
    if err != nil {
        t.common.errorf("Failed to assemble: %v\n%s", err, out)
    }
    let mutable want = regexp::must_compile("\\sAUIPC\\s\\$0, \\$0, X31.*\\n.*\\sJALR\\sX.*, X31")
    if not want.match(out) {
        t.common.error("Missing assembly instructions")
    }
    cmd = testenv::command(t, testenv::go_tool_path(t), "build", "-o", "x.exe", "-ldflags=-linkmode=internal")
    cmd.dir = dir
    cmd.env = os::environ().appending_all(["GOARCH=riscv64", "GOOS=linux"])
    (out, err) = cmd.combined_output()
    if err != nil {
        t.common.errorf("Build failed: %v, output: %s", err, out)
    }
    if runtime::GOARCH == "riscv64" and runtime::GOOS == "linux" {
        cmd = testenv::command(t, filepath::join(dir, "x.exe"))
        (out, err) = cmd.combined_output()
        if err != nil {
            t.common.errorf("Failed to run test binary: %v", err)
        }
        if out as string != "2" {
            t.common.errorf("Got test output %q, want \"2\"", out as string)
        }
    }
    if runtime::GOARCH == "riscv64" and testenv::has_cgo() {
        let mutable cmd = testenv::command(t, testenv::go_tool_path(t), "build", "-o", "x.exe", "-ldflags=-linkmode=external")
        cmd.dir = dir
        cmd.env = os::environ().appending_all(["GOARCH=riscv64", "GOOS=linux"])
        let (mutable out, mutable err) = cmd.combined_output()
        if err != nil {
            t.common.errorf("Build failed: %v, output: %s", err, out)
        }
        if runtime::GOARCH == "riscv64" and runtime::GOOS == "linux" {
            cmd = testenv::command(t, filepath::join(dir, "x.exe"))
            (out, err) = cmd.combined_output()
            if err != nil {
                t.common.errorf("Failed to run test binary: %v", err)
            }
            if out as string != "2" {
                t.common.errorf("Got test output %q, want \"2\"", out as string)
            }
        }
    }
}

function gen_large_call(buf: &bytes::Buffer) {
    fmt::fprintln(buf, "TEXT ·x(SB),0,$0-8")
    fmt::fprintln(buf, "MOV  X0, X10")
    fmt::fprintln(buf, "CALL ·y(SB)")
    fmt::fprintln(buf, "ADD $1, X10, X10")
    fmt::fprintln(buf, "MOV X10, r+0(FP)")
    fmt::fprintln(buf, "RET")
    {
        let mutable i = 0
        while i < 1 << 18 {
            fmt::fprintln(buf, "ADD $0, X5, X0")
            i += 1
        }
    }
    fmt::fprintln(buf, "ADD $1, X10, X10")
    fmt::fprintln(buf, "RET")
    fmt::fprintln(buf, "TEXT ·y(SB),0,$0-0")
    fmt::fprintln(buf, "ADD $1, X10, X10")
    fmt::fprintln(buf, "RET")
}

// test_large_jump generates a large jump (>1MB of text) with a JMP to the
// end of the function, in order to ensure that it assembles correctly.
// This requires the use of AUIPC+JALR instruction sequences.
export function test_large_jump(mutable t: &testing::T) {
    if testing::short() {
        t.common.skip("Skipping test in short mode")
    }
    testenv::must_have_go_build(t)
    let dir = t.common.temp_dir()
    {
        let err = os::write_file(filepath::join(dir, "go.mod"), "module largejump" as [byte], 0o644)
        if err != nil {
            t.common.fatalf("Failed to write file: %v\n", err)
        }
    }
    let main = "package main\n\nimport \"fmt\"\n\nfunc main() {\n        fmt.Print(x())\n}\n\nfunc x() uint64\n"
    {
        let err = os::write_file(filepath::join(dir, "x.go"), main as [byte], 0o644)
        if err != nil {
            t.common.fatalf("failed to write main: %v\n", err)
        }
    }
    let mutable buf = bytes::new_buffer(([byte])::with_capacity(7000000))
    gen_large_jump(buf)
    let tmpfile = filepath::join(dir, "x.s")
    {
        let err = os::write_file(tmpfile, buf.bytes(), 0o644)
        if err != nil {
            t.common.fatalf("Failed to write file: %v\n", err)
        }
    }
    let mutable cmd = exec::command(testenv::go_tool_path(t), "tool", "asm", "-o", filepath::join(dir, "x.o"), "-S", tmpfile)
    cmd.env = os::environ().appending_all(["GOARCH=riscv64", "GOOS=linux"])
    let (mutable out, mutable err) = cmd.combined_output()
    if err != nil {
        t.common.errorf("Failed to assemble: %v\n%s", err, out)
    }
    let mutable want = regexp::must_compile("\\sAUIPC\\s\\$\\d+, X31.*\\n.*\\sJALR\\sX0, \\$\\d+, ?X31")
    if not want.match(out) {
        t.common.error("Missing assembly instructions")
        t.common.errorf("%s", out)
    }
    cmd = testenv::command(t, testenv::go_tool_path(t), "build", "-o", "x.exe")
    cmd.dir = dir
    cmd.env = os::environ().appending_all(["GOARCH=riscv64", "GOOS=linux"])
    (out, err) = cmd.combined_output()
    if err != nil {
        t.common.errorf("Build failed: %v, output: %s", err, out)
    }
    if runtime::GOARCH == "riscv64" and runtime::GOOS == "linux" {
        cmd = testenv::command(t, filepath::join(dir, "x.exe"))
        (out, err) = cmd.combined_output()
        if err != nil {
            t.common.errorf("Failed to run test binary: %v", err)
        }
        if out as string != "1" {
            t.common.errorf("Got test output %q, want \"1\"", out as string)
        }
    }
}

function gen_large_jump(buf: &bytes::Buffer) {
    fmt::fprintln(buf, "TEXT ·x(SB),0,$0-8")
    fmt::fprintln(buf, "MOV  X0, X10")
    fmt::fprintln(buf, "JMP end")
    {
        let mutable i = 0
        while i < 1 << 18 {
            fmt::fprintln(buf, "ADD $0, X5, X0")
            i += 1
        }
    }
    fmt::fprintln(buf, "ADD $1, X10, X10")
    fmt::fprintln(buf, "end:")
    fmt::fprintln(buf, "ADD $1, X10, X10")
    fmt::fprintln(buf, "MOV X10, r+0(FP)")
    fmt::fprintln(buf, "RET")
}

// Issue 20348.
export function test_no_ret(mutable t: &testing::T) {
    let dir = t.common.temp_dir()
    let tmpfile = filepath::join(dir, "x.s")
    {
        let err = os::write_file(tmpfile, "TEXT ·stub(SB),$0-0\nNOP\n" as [byte], 0o644)
        if err != nil {
            t.common.fatal(err)
        }
    }
    let mutable cmd = testenv::command(t, testenv::go_tool_path(t), "tool", "asm", "-o", filepath::join(dir, "x.o"), tmpfile)
    cmd.env = os::environ().appending_all(["GOARCH=riscv64", "GOOS=linux"])
    {
        let (out, err) = cmd.combined_output()
        if err != nil {
            t.common.errorf("%v\n%s", err, out)
        }
    }
}

export function test_immediate_splitting(mutable t: &testing::T) {
    let dir = t.common.temp_dir()
    let tmpfile = filepath::join(dir, "x.s")
    let asm = "\nTEXT _stub(SB),$0-0\n\tLB\t4096(X5), X6\n\tLH\t4096(X5), X6\n\tLW\t4096(X5), X6\n\tLD\t4096(X5), X6\n\tLBU\t4096(X5), X6\n\tLHU\t4096(X5), X6\n\tLWU\t4096(X5), X6\n\tSB\tX6, 4096(X5)\n\tSH\tX6, 4096(X5)\n\tSW\tX6, 4096(X5)\n\tSD\tX6, 4096(X5)\n\n\tFLW\t4096(X5), F6\n\tFLD\t4096(X5), F6\n\tFSW\tF6, 4096(X5)\n\tFSD\tF6, 4096(X5)\n\n\tMOVB\t4096(X5), X6\n\tMOVH\t4096(X5), X6\n\tMOVW\t4096(X5), X6\n\tMOV\t4096(X5), X6\n\tMOVBU\t4096(X5), X6\n\tMOVHU\t4096(X5), X6\n\tMOVWU\t4096(X5), X6\n\n\tMOVB\tX6, 4096(X5)\n\tMOVH\tX6, 4096(X5)\n\tMOVW\tX6, 4096(X5)\n\tMOV\tX6, 4096(X5)\n\n\tMOVF\t4096(X5), F6\n\tMOVD\t4096(X5), F6\n\tMOVF\tF6, 4096(X5)\n\tMOVD\tF6, 4096(X5)\n"
    {
        let err = os::write_file(tmpfile, asm as [byte], 0o644)
        if err != nil {
            t.common.fatal(err)
        }
    }
    let mutable cmd = testenv::command(t, testenv::go_tool_path(t), "tool", "asm", "-o", filepath::join(dir, "x.o"), tmpfile)
    cmd.env = os::environ().appending_all(["GOARCH=riscv64", "GOOS=linux"])
    {
        let (out, err) = cmd.combined_output()
        if err != nil {
            t.common.errorf("%v\n%s", err, out)
        }
    }
}

export function test_branch(mutable t: &testing::T) {
    if runtime::GOARCH != "riscv64" {
        t.common.skip("Requires riscv64 to run")
    }
    testenv::must_have_go_build(t)
    let mutable cmd = testenv::command(t, testenv::go_tool_path(t), "test")
    cmd.dir = "testdata/testbranch"
    {
        let (out, err) = testenv::clean_cmd_env(cmd).combined_output()
        if err != nil {
            t.common.errorf("Branch test failed: %v\n%s", err, out)
        }
    }
}

export function test_min_max(mutable t: &testing::T) {
    if runtime::GOARCH != "riscv64" {
        t.common.skip("Requires riscv64 to run")
    }
    testenv::must_have_go_build(t)
    let mutable cmd = testenv::command(t, testenv::go_tool_path(t), "test")
    cmd.dir = "testdata/testminmax"
    {
        let (out, err) = testenv::clean_cmd_env(cmd).combined_output()
        if err != nil {
            t.common.errorf("Min max test failed: %v\n%s", err, out)
        }
    }
}

export function test_pc_align(mutable t: &testing::T) {
    let dir = t.common.temp_dir()
    let tmpfile = filepath::join(dir, "x.s")
    let asm = "\nTEXT _stub(SB),$0-0\n\tFENCE\n\tPCALIGN\t$8\n\tFENCE\n\tRET\n"
    {
        let err = os::write_file(tmpfile, asm as [byte], 0o644)
        if err != nil {
            t.common.fatal(err)
        }
    }
    let mutable cmd = exec::command(testenv::go_tool_path(t), "tool", "asm", "-o", filepath::join(dir, "x.o"), "-S", tmpfile)
    cmd.env = os::environ().appending_all(["GOARCH=riscv64", "GOOS=linux"])
    let (out, err) = cmd.combined_output()
    if err != nil {
        t.common.errorf("Failed to assemble: %v\n%s", err, out)
    }
    let mutable want = regexp::must_compile("0x0000 0f 00 f0 0f 13 00 00 00 0f 00 f0 0f (82 80|67 80 00 00) ")
    if not want.match(out) {
        t.common.errorf("PCALIGN test failed - got %s\nwant %s", out, want)
    }
}

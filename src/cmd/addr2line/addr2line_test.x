// Copyright 2014 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// Translated from go1.27.5 src/cmd/addr2line/addr2line_test.go
module main

import bufio
import bytes
import internal.testenv
import os
import path.filepath
import runtime
import strings
import testing

// test_main executes the test binary as the addr2line command if
// GO_ADDR2LINETEST_IS_ADDR2LINE is set, and runs the tests otherwise.
export function test_main(mutable m: &testing::M) {
    if os::getenv("GO_ADDR2LINETEST_IS_ADDR2LINE") != "" {
        main()
        os::exit(0)
    }
    os::setenv("GO_ADDR2LINETEST_IS_ADDR2LINE", "1")
    os::exit(m.run())
}

function load_syms(mutable t: &testing::T, dbg_exe_path: string) -> {string: string} {
    let mutable cmd = testenv::command(t, testenv::go_tool_path(t), "tool", "nm", dbg_exe_path)
    let (out, err) = cmd.combined_output()
    if err != nil {
        t.common.fatalf("%v: %v\n%s", cmd, err, out as string)
    }
    let mutable syms = ({string: string})::new()
    let mutable scanner = bufio::new_scanner(bytes::new_reader(out))
    while scanner.scan() {
        let f = strings::fields(scanner.text())
        if f.length() < 3 {
            continue
        }
        syms[f[2]] = f[0]
    }
    {
        let err = scanner.err()
        if err != nil {
            t.common.fatalf("error reading symbols: %v", err)
        }
    }
    return syms
}

function run_addr2_line(mutable t: &testing::T, dbg_exe_path: string, addr: string) -> (string, string, string) {
    let mutable funcname: string = ""
    let mutable cmd = testenv::command(t, testenv::executable(t), dbg_exe_path)
    cmd.stdin = strings::new_reader(addr)
    let (out, err) = cmd.combined_output()
    if err != nil {
        t.common.fatalf("go tool addr2line %v: %v\n%s", os::args[0], err, out as string)
    }
    let mutable f = strings::split(out as string, "\n")
    if f.length() < 3 and f[2] == "" {
        t.common.fatal("addr2line output must have 2 lines")
    }
    funcname = f[0]
    let path_and_line_no = f[1]
    f = strings::split(path_and_line_no, ":")
    if runtime::GOOS == "windows" and f.length() == 3 {
        f = [f[0] + ":" + f[1], f[2]]
    }
    if f.length() != 2 {
        t.common.fatalf("no line number found in %q", path_and_line_no)
    }
    return (funcname, f[0], f[1])
}

const SYM_NAME = "cmd/addr2line.TestAddr2Line"

function test_addr2_line_inner(mutable t: &testing::T, dbg_exe_path: string, addr: string) {
    let (func_name, mutable src_path, src_line_no) = run_addr2_line(t, dbg_exe_path, addr)
    if SYM_NAME != func_name {
        t.common.fatalf("expected function name %v; got %v", SYM_NAME, func_name)
    }
    let (fi1, mutable err) = os::stat("addr2line_test.go")
    if err != nil {
        t.common.fatalf("Stat failed: %v", err)
    }
    src_path = filepath::from_slash(src_path)
    let mutable fi2: os::FileInfo = nil
    (fi2, err) = os::stat(src_path)
    if err != nil {
        t.common.fatalf("Stat failed: %v", err)
    }
    if not os::same_file(fi1, fi2) {
        t.common.fatalf("addr2line_test.go and %s are not same file", src_path)
    }
    {
        let want = "102"
        if src_line_no != want {
            t.common.fatalf("line number = %v; want %s", src_line_no, want)
        }
    }
}

// This is line 101. The test depends on that.
export function test_addr2_line(mutable t: &testing::T) {
    testenv::must_have_go_build(t)
    let tmp_dir = t.common.temp_dir()
    let exepath = filepath::join(tmp_dir, "testaddr2line_test.exe")
    let (out, err) = testenv::command(t, testenv::go_tool_path(t), "test", "-c", "-o", exepath, "cmd/addr2line").combined_output()
    if err != nil {
        t.common.fatalf("go test -c -o %v cmd/addr2line: %v\n%s", exepath, err, out as string)
    }
    let syms = load_syms(t, exepath)
    test_addr2_line_inner(t, exepath, syms[SYM_NAME])
    test_addr2_line_inner(t, exepath, "0x" + syms[SYM_NAME])
}

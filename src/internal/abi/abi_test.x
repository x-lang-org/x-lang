// Copyright 2021 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// Translated from go1.27.5 src/internal/abi/abi_test.go
module abi_test

import internal.abi
import internal.testenv
import path.filepath
import strings
import testing
import unsafe as _

//go:linkname test_func_pc internal/abi.TestFuncPC
export function test_func_pc(mutable t: &testing::T) {
    let pc_from_asm = abi::func_pc_test_fn_addr
    let mutable pc_from_go = abi::func_pc_test()
    if pc_from_go != pc_from_asm {
        t.errorf("FuncPC returns wrong PC, want %x, got %x", pc_from_asm, pc_from_go)
    }
    pc_from_go = abi::func_pcabi0(abi::func_pc_test_fn)
    if pc_from_go != pc_from_asm {
        t.errorf("FuncPC returns wrong PC, want %x, got %x", pc_from_asm, pc_from_go)
    }
}

//go:linkname test_func_pc_compile_error internal/abi.TestFuncPCCompileError
export function test_func_pc_compile_error(mutable t: &testing::T) {
    testenv::must_have_go_build(t)
    let tmpdir = t.temp_dir()
    let asm_src = filepath::join("testdata", "x.s")
    let go_src = filepath::join("testdata", "x.go")
    let symabi = filepath::join(tmpdir, "symabi")
    let obj = filepath::join(tmpdir, "x.o")
    let importcfgfile = filepath::join(tmpdir, "hello.importcfg")
    testenv::write_importcfg(t, importcfgfile, nil, "internal/abi")
    let mutable cmd = testenv::command(t, testenv::go_tool_path(t), "tool", "asm", "-p=p", "-gensymabis", "-o", symabi, asm_src)
    let (mutable out, mutable err) = cmd.combined_output()
    if err != nil {
        t.fatalf("go tool asm -gensymabis failed: %v\n%s", err, out)
    }
    cmd = testenv::command(t, testenv::go_tool_path(t), "tool", "compile", "-importcfg=" + importcfgfile, "-p=p", "-symabis", symabi, "-o", obj, go_src)
    (out, err) = cmd.combined_output()
    if err == nil {
        t.fatalf("go tool compile did not fail")
    }
    let want = ["x.go:17", "x.go:18", "x.go:20"]
    let mutable got = strings::split(out as string, "\n")
    if got[got.length() - 1] == "" {
        got = got[..<got.length() - 1]
    }
    for (i, s) in got {
        if not strings::contains(s, want[i]) {
            t.errorf("did not error on line %s", want[i])
        }
    }
    if got.length() != want.length() {
        t.errorf("unexpected number of errors, want %d, got %d", want.length(), got.length())
    }
    if t.failed() {
        t.logf("output:\n%s", out as string)
    }
}

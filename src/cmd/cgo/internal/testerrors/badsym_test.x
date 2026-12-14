// Copyright 2020 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// Translated from go1.27.5 src/cmd/cgo/internal/testerrors/badsym_test.go
module errorstest

import bytes
import cmd.internal.quoted
import internal.testenv
import os
import os.exec
import path.filepath
import strings
import testing
import unicode

const MAGIC_INPUT = "abcdefghijklmnopqrstuvwxyz0123"

const MAGIC_REPLACE = "\n//go:cgo_ldflag \"-badflag\"\n//"

const C_SYMBOL = "BadSymbol" + MAGIC_INPUT + "Name"

const C_DEF_SOURCE = "int " + C_SYMBOL + " = 1;"

const C_REF_SOURCE = "extern int " + C_SYMBOL + "; int F() { return " + C_SYMBOL + "; }"

// GO_SOURCE is the source code for the trivial Go file we use.
// We will replace TMPDIR with the temporary directory name.
const GO_SOURCE = "\npackage main\n\n// #cgo LDFLAGS: TMPDIR/cbad.o TMPDIR/cbad.so\n// extern int F();\nimport \"C\"\n\nfunc main() {\n\tprintln(C.F())\n}\n"

export function test_bad_symbol(mutable t: &testing::T) {
    testenv::must_have_go_build(t)
    testenv::must_have_cgo(t)
    let dir = t.common.temp_dir()
    let mkdir = function(base: string) -> string {
        let ret = filepath::join(dir, base)
        {
            let err = os::mkdir(ret, 0o755)
            if err != nil {
                t.common.fatal(err)
            }
        }
        return ret
    }
    let cdir = mkdir("c")
    let godir = mkdir("go")
    let make_file = function(mdir: string, base: string, source: string) -> string {
        let ret = filepath::join(mdir, base)
        {
            let err = os::write_file(ret, source as [byte], 0o644)
            if err != nil {
                t.common.fatal(err)
            }
        }
        return ret
    }
    let c_def_file = make_file(cdir, "cdef.c", C_DEF_SOURCE)
    let c_ref_file = make_file(cdir, "cref.c", C_REF_SOURCE)
    let cc_cmd = c_compiler_cmd(t)
    let c_compile = function(arg: string, base: string, src: string) -> string {
        let out = filepath::join(cdir, base)
        let run = cc_cmd.appending_all([arg, "-o", out, src])
        let (output, err) = exec::command(run[0], run[1..]...).combined_output()
        if err != nil {
            t.common.log(run)
            t.common.logf("%s", output)
            t.common.fatal(err)
        }
        {
            let err = os::remove(src)
            if err != nil {
                t.common.fatal(err)
            }
        }
        return out
    }
    let c_shared = c_compile("-shared", "c.so", c_def_file)
    let c_obj = c_compile("-c", "c.o", c_ref_file)
    let rewrite = function(from: string, to: string) {
        let (mutable obj, err) = os::read_file(from)
        if err != nil {
            t.common.fatal(err)
        }
        if bytes::count(obj, MAGIC_INPUT as [byte]) == 0 {
            t.common.fatalf("%s: did not find magic string", from)
        }
        if MAGIC_INPUT.length() != MAGIC_REPLACE.length() {
            t.common.fatalf("internal test error: different magic lengths: %d != %d", MAGIC_INPUT.length(), MAGIC_REPLACE.length())
        }
        obj = bytes::replace_all(obj, MAGIC_INPUT as [byte], MAGIC_REPLACE as [byte])
        {
            let err = os::write_file(to, obj, 0o644)
            if err != nil {
                t.common.fatal(err)
            }
        }
    }
    let c_bad_shared = filepath::join(godir, "cbad.so")
    rewrite(c_shared, c_bad_shared)
    let c_bad_obj = filepath::join(godir, "cbad.o")
    rewrite(c_obj, c_bad_obj)
    let go_source_bad_object = strings::replace_all(GO_SOURCE, "TMPDIR", godir)
    make_file(godir, "go.go", go_source_bad_object)
    make_file(godir, "go.mod", "module badsym")
    let mutable cmd = exec::command(testenv::go_tool_path(t), "build", "-ldflags=-v")
    cmd.dir = godir
    let (output, err) = cmd.combined_output()
    if err == nil {
        t.common.errorf("go build succeeded unexpectedly")
    }
    t.common.logf("%s", output)
    for line in bytes::split(output, "\n" as [byte]) {
        if bytes::contains(line, "dynamic symbol" as [byte]) and bytes::contains(line, "contains unsupported character" as [byte]) {
            continue
        }
        if bytes::contains(line, "-badflag" as [byte]) {
            t.common.error("output should not mention -badflag")
        }
        if bytes::contains(line, "unrecognized" as [byte]) or bytes::contains(output, "unknown" as [byte]) {
            t.common.error("problem should have been caught before invoking C linker")
        }
    }
}

function c_compiler_cmd(mutable t: &testing::T) -> [string] {
    let (mutable cc, err) = quoted::split(go_env(t, "CC"))
    if err != nil {
        t.common.skipf("parsing go env CC: %s", err)
    }
    if cc.length() == 0 {
        t.common.skipf("no C compiler")
    }
    testenv::must_have_exec_path(t, cc[0])
    let out = go_env(t, "GOGCCFLAGS")
    let mutable quote = '\000'
    let mutable start = 0
    let mutable last_space = true
    let mutable backslash = false
    let s = out
    for (i, c) in s {
        if quote == '\000' and unicode::is_space(c) {
            if not last_space {
                cc = cc.appending(s[start..<i])
                last_space = true
            }
        } else {
            if last_space {
                start = i
                last_space = false
            }
            if quote == '\000' and not backslash and (c == '"' or c == '\'') {
                quote = c
                backslash = false
            } else if not backslash and quote == c {
                quote = '\000'
            } else if (quote == '\000' or quote == '"') and not backslash and c == '\\' {
                backslash = true
            } else {
                backslash = false
            }
        }
    }
    if not last_space {
        cc = cc.appending(s[start..])
    }
    cc = cc[..<cc.length()].clip()
    return cc
}

function go_env(mutable t: &testing::T, key: string) -> string {
    let (out, err) = exec::command("go", "env", key).combined_output()
    if err != nil {
        t.common.logf("go env %s\n", key)
        t.common.logf("%s", out)
        t.common.fatal(err)
    }
    return strings::trim_space(out as string)
}

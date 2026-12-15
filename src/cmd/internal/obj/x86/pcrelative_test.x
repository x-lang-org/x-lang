// Copyright 2017 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// X 0.0.3 — src/cmd/internal/obj/x86/pcrelative_test.x
module x86_test

import bytes
import fmt
import internal.testenv
import os
import path.filepath
import testing

const ASM_DATA = "\nGLOBL zeros<>(SB),8,$64\nTEXT ·testASM(SB),4,$0\nVMOVUPS zeros<>(SB), %s // PC relative relocation is off by 1, for Y8-Y15, Z8-15 and Z24-Z31\nRET\n"

const GO_DATA = "\npackage main\n\nfunc testASM()\n\nfunc main() {\n\ttestASM()\n}\n"

function objdump_output(mutable t: &testing::T, mname: string, source: string) -> [byte] {
    let tmpdir = t.temp_dir()
    let mutable err = os::write_file(filepath::join(tmpdir, "go.mod"), fmt::sprintf("module %s\n", mname) as [byte], 0o666)
    if err != nil {
        t.fatal(err)
    }
    let (mutable tmpfile, _re_0_1) = os::create(filepath::join(tmpdir, "input.s"))
    err = _re_0_1
    if err != nil {
        t.fatal(err)
    }
    defer tmpfile.close()
    (_, err) = tmpfile.write_string(source)
    if err != nil {
        t.fatal(err)
    }
    let (mutable tmpfile2, _re_1_1) = os::create(filepath::join(tmpdir, "input.go"))
    err = _re_1_1
    if err != nil {
        t.fatal(err)
    }
    defer tmpfile2.close()
    (_, err) = tmpfile2.write_string(GO_DATA)
    if err != nil {
        t.fatal(err)
    }
    let mutable cmd = testenv::command(t, testenv::go_tool_path(t), "build", "-o", filepath::join(tmpdir, "output"))
    cmd.env = os::environ().appending_all(["GOARCH=amd64", "GOOS=linux", "GOPATH=" + filepath::join(tmpdir, "_gopath")])
    cmd.dir = tmpdir
    let (out, _re_2_1) = cmd.combined_output()
    err = _re_2_1
    if err != nil {
        t.fatalf("error %s output %s", err, out)
    }
    let mutable cmd2 = testenv::command(t, testenv::go_tool_path(t), "tool", "objdump", "-s", "testASM", filepath::join(tmpdir, "output"))
    cmd2.env = cmd.env
    cmd2.dir = tmpdir
    let (objout, _re_3_1) = cmd2.combined_output()
    err = _re_3_1
    if err != nil {
        t.fatalf("error %s output %s", err, objout)
    }
    return objout
}

export function test_vex_evex_p_crelative(mutable t: &testing::T) {
    testenv::must_have_go_build(t)
    label 'loop:
    for reg in (([string]) { "Y0", "Y8", "Z0", "Z8", "Z16", "Z24" }) {
        let asm = fmt::sprintf(ASM_DATA, reg)
        let objout = objdump_output(t, "pcrelative", asm)
        let data = bytes::split(objout, "\n" as [byte])
        {
            let mutable idx = data.length() - 1
            while idx >= 0 {
                if bytes::contains(data[idx], "RET" as [byte]) {
                    if testing::short() {
                        break 'loop
                    }
                    continue 'loop
                }
                idx -= 1
            }
        }
        t.errorf("VMOVUPS zeros<>(SB), %s overwrote RET", reg)
    }
}

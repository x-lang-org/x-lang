// Copyright 2017 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// Translated from go1.27.5 src/cmd/internal/obj/x86/pcrelative_test.go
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
    let tmpdir = t.common.temp_dir()
    let mutable err = os::write_file(filepath::join(tmpdir, "go.mod"), fmt::sprintf("module %s\n", mname) as [byte], 0o666)
    if err != nil {
        t.common.fatal(err)
    }
    let mutable tmpfile: &os::File = nil
    (tmpfile, err) = os::create(filepath::join(tmpdir, "input.s"))
    if err != nil {
        t.common.fatal(err)
    }
    defer tmpfile.close()
    (_, err) = tmpfile.write_string(source)
    if err != nil {
        t.common.fatal(err)
    }
    let mutable tmpfile2: &os::File = nil
    (tmpfile2, err) = os::create(filepath::join(tmpdir, "input.go"))
    if err != nil {
        t.common.fatal(err)
    }
    defer tmpfile2.close()
    (_, err) = tmpfile2.write_string(GO_DATA)
    if err != nil {
        t.common.fatal(err)
    }
    let mutable cmd = testenv::command(t, testenv::go_tool_path(t), "build", "-o", filepath::join(tmpdir, "output"))
    cmd.env = os::environ().appending_all(["GOARCH=amd64", "GOOS=linux", "GOPATH=" + filepath::join(tmpdir, "_gopath")])
    cmd.dir = tmpdir
    let mutable out: [byte] = nil
    (out, err) = cmd.combined_output()
    if err != nil {
        t.common.fatalf("error %s output %s", err, out)
    }
    let mutable cmd2 = testenv::command(t, testenv::go_tool_path(t), "tool", "objdump", "-s", "testASM", filepath::join(tmpdir, "output"))
    cmd2.env = cmd.env
    cmd2.dir = tmpdir
    let mutable objout: [byte] = nil
    (objout, err) = cmd2.combined_output()
    if err != nil {
        t.common.fatalf("error %s output %s", err, objout)
    }
    return objout
}

export function test_vex_evex_p_crelative(mutable t: &testing::T) {
    testenv::must_have_go_build(t)
    label 'loop:
    for reg in ["Y0", "Y8", "Z0", "Z8", "Z16", "Z24"] {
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
        t.common.errorf("VMOVUPS zeros<>(SB), %s overwrote RET", reg)
    }
}

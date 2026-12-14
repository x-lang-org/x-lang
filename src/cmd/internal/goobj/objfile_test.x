// Copyright 2020 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// Translated from go1.27.5 src/cmd/internal/goobj/objfile_test.go
module goobj

import bufio
import bytes
import fmt
import internal.buildcfg
import internal.testenv
import os
import testing
import cmd.internal.bio
import cmd.internal.objabi

function dummy_writer(buf: &bytes::Buffer) -> &Writer {
    let wr = &bio::Writer { writer: bufio::new_writer(buf) }
    return new_writer(wr)
}

export function test_read_write(mutable t: &testing::T) {
    let mutable buf = bytes::Buffer {}
    let mutable w = dummy_writer(&buf)
    let mutable s: Sym = Sym::zero()
    s.set_abi(1)
    s.set_type(objabi::STEXT as uint8)
    s.set_flag(0x12)
    s.set_siz(12345)
    s.set_align(8)
    s.write(w)
    let mutable r: Reloc = Reloc::zero()
    r.set_off(12)
    r.set_siz(4)
    r.set_type(objabi::R_ADDR as uint16)
    r.set_add(54321)
    r.set_sym(SymRef { pkg_idx: 11, sym_idx: 22 })
    r.write(w)
    let mutable a: Aux = Aux::zero()
    a.set_type(AUX_FUNC_INFO)
    a.set_sym(SymRef { pkg_idx: 33, sym_idx: 44 })
    a.write(w)
    w.wr.writer.flush()
    let mutable b = buf.bytes()
    let mutable s2: Sym = Sym::zero()
    s2.from_bytes(b)
    if s2.abi() != 1 or s2.type() != objabi::STEXT as uint8 or s2.flag() != 0x12 or s2.siz() != 12345 or s2.align() != 8 {
        t.common.errorf("read Sym2 mismatch: got %v %v %v %v %v", s2.abi(), s2.type(), s2.flag(), s2.siz(), s2.align())
    }
    b = b[SYM_SIZE..]
    let mutable r2: Reloc = Reloc::zero()
    r2.from_bytes(b)
    if r2.off() != 12 or r2.siz() != 4 or r2.type() != objabi::R_ADDR as uint16 or r2.add() != 54321 or r2.sym() != SymRef { pkg_idx: 11, sym_idx: 22 } {
        t.common.errorf("read Reloc2 mismatch: got %v %v %v %v %v", r2.off(), r2.siz(), r2.type(), r2.add(), r2.sym())
    }
    b = b[RELOC_SIZE..]
    let mutable a2: Aux = Aux::zero()
    a2.from_bytes(b)
    if a2.type() != AUX_FUNC_INFO or a2.sym() != SymRef { pkg_idx: 33, sym_idx: 44 } {
        t.common.errorf("read Aux2 mismatch: got %v %v", a2.type(), a2.sym())
    }
}

let issue41621prolog = "\npackage main\nvar lines = []string{\n"

let issue41621epilog = "\n}\nfunc getLines() []string {\n\treturn lines\n}\nfunc main() {\n\tprintln(getLines())\n}\n"

export function test_issue41621_large_number_of_relocations(mutable t: &testing::T) {
    if testing::short() or buildcfg::goarch != "amd64" {
        t.common.skipf("Skipping large number of relocations test in short mode or on %s", buildcfg::goarch)
    }
    testenv::must_have_go_build(t)
    let tmpdir = t.common.temp_dir()
    let mutable w = bytes::Buffer {}
    w.write_string(issue41621prolog)
    {
        let mutable i = 0
        while i < 1048576 + 13 {
            fmt::fprintf(&w, "\t\"%d\",\n", i)
            i += 1
        }
    }
    w.write_string(issue41621epilog)
    let mutable err = os::write_file(tmpdir + "/large.go", w.bytes(), 0o666)
    if err != nil {
        t.common.fatalf("can't write output: %v\n", err)
    }
    w.reset()
    fmt::fprintf(&w, "module issue41621\n\ngo 1.12\n")
    err = os::write_file(tmpdir + "/go.mod", w.bytes(), 0o666)
    if err != nil {
        t.common.fatalf("can't write output: %v\n", err)
    }
    w.reset()
    let mutable cmd = testenv::command(t, testenv::go_tool_path(t), "build", "-o", "large")
    cmd.dir = tmpdir
    let mutable out: [byte] = nil
    (out, err) = cmd.combined_output()
    if err != nil {
        t.common.fatalf("Build failed: %v, output: %s", err, out)
    }
}

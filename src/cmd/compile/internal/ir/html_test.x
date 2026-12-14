// Copyright 2026 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// Translated from go1.27.5 src/cmd/compile/internal/ir/html_test.go
module ir

import cmd.compile.internal.base
import cmd.compile.internal.types
import cmd.internal.obj
import cmd.internal.src
import os
import path.filepath
import strings
import testing

export function test_html_writer(mutable t: &testing::T) {
    base::ctxt = &obj::Link {}
    let tmp_dir = t.common.temp_dir()
    let mutable fn = &Func { nname: &Name { sym_field: &types::Sym { name: "TestFunc" } } }
    fn.mini_node.op_field = ODCLFUNC
    let out_file = filepath::join(tmp_dir, "test.html")
    let mutable w = new_html_writer(out_file, fn, "")
    if w == nil {
        t.common.fatalf("Failed to create HTMLWriter")
    }
    w.html_writer_base.write_phase("phase1", "Phase 1")
    let pos_base = src::new_file_base("test.go", "test.go")
    let pos = src::make_pos(pos_base, 10, 1)
    let mutable n = &Name { sym_field: &types::Sym { name: "VarX" }, class: PAUTO }
    n.mini_expr.mini_node.op_field = ONAME
    n.mini_expr.mini_node.pos_field = base::ctxt.pos_table.x_pos(pos)
    fn.body = [n]
    w.html_writer_base.write_phase("phase2", "Phase 2")
    let mutable n2 = &Name { sym_field: &types::Sym { name: "<Bad>" }, class: PAUTO }
    n2.mini_expr.mini_node.op_field = ONAME
    fn.body = [n2]
    w.html_writer_base.write_phase("phase3", "Phase 3")
    w.html_writer_base.close("Writing html ast output for %s to %s\n", pkg_func_name(w.func), w.html_writer_base.path_field)
    let (content, err) = os::read_file(out_file)
    if err != nil {
        t.common.fatalf("Failed to read output file: %v", err)
    }
    let s = content as string
    if s.length() == 0 {
        t.common.errorf("Output file is empty")
    }
    let expected = [
        "<html>", "Phase 1", "Phase 2", "Phase 2", "VarX", "NAME", "&lt;Bad&gt;", "resizer",
        "loc-", "line-number", "sym-", "variable-name"
    ]
    for e in expected {
        if not strings::contains(s, e) {
            t.common.errorf("Output missing %q", e)
        }
    }
}

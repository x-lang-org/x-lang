// buildrun
//x:build !js && !wasip1
// Copyright 2021 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.
// Ensure that runtime traceback does not infinite loop for
// the testcase below.

// X 0.0.1 — test/fixedbugs/issue46234.x
module main

import bytes
import io.ioutil
import log
import os
import os.exec
import path.filepath

const PROG = "\n\npackage main\n\nimport \"context\"\n\nvar gpi *int\n\ntype nAO struct {\n\teE bool\n}\n\ntype NAO func(*nAO)\n\nfunc WEA() NAO {\n\treturn func(o *nAO) { o.eE = true }\n}\n\ntype R struct {\n\tcM *CM\n}\n\ntype CM int\n\ntype A string\n\nfunc (m *CM) NewA(ctx context.Context, cN string, nn *nAO, opts ...NAO) (*A, error) {\n\tfor _, o := range opts {\n\t\to(nn)\n\t}\n\ts := A(\"foo\")\n\treturn &s, nil\n}\n\nfunc (r *R) CA(ctx context.Context, cN string, nn *nAO) (*int, error) {\n\tcA, err := r.cM.NewA(ctx, cN, nn, WEA(), WEA())\n\tif err == nil {\n\t\treturn nil, err\n\t}\n\tprintln(cA)\n\tx := int(42)\n\treturn &x, nil\n}\n\nfunc main() {\n\tc := CM(1)\n\tr := R{cM: &c}\n\tvar ctx context.Context\n\tnnr := nAO{}\n\tpi, err := r.CA(ctx, \"foo\", nil)\n\tif err != nil {\n\t\tpanic(\"bad\")\n\t}\n\tprintln(nnr.eE)\n\tgpi = pi\n}\n"

function main() {
    let (dir, mutable err) = ioutil::temp_dir("", "46234")
    if err != nil {
        log::fatal(err)
    }
    defer os::remove_all(dir)
    let file = filepath::join(dir, "main.go")
    {
        let err = ioutil::write_file(file, PROG as [byte], 0o655)
        if err != nil {
            log::fatalf("Write error %v", err)
        }
    }
    let mutable cmd = exec::command("go", "run", file)
    let mutable output: [byte] = nil
    (output, err) = cmd.combined_output()
    if err == nil {
        log::fatalf("Passed, expected an error")
    }
    let want = "nil pointer dereference" as [byte]
    if not bytes::contains(output, want) {
        log::fatalf("Unmatched error message %q:\nin\n%s\nError: %v", want, output, err)
    }
}

// run
//x:build !js && !wasip1 && gc
// Copyright 2017 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.
// As of "Mon 6 Nov 2017", run.go doesn't yet have proper
// column matching so instead match the output manually
// by exec-ing

// X 0.0.1 — test/fixedbugs/issue21317.x
module main

import fmt
import io.ioutil
import log
import os
import os.exec
import strings

function main() {
    let (mutable f, mutable err) = ioutil::temp_file("", "issue21317.go")
    if err != nil {
        log::fatal(err)
    }
    fmt::fprintf(f, "\npackage main\n\nimport \"fmt\"\n\nfunc main() {\n        n, err := fmt.Println(1)\n}\n")
    f.close()
    defer os::remove_all(f.name())
    let mutable cmd = exec::command("go", "tool", "compile", "-p=main", "-importcfg=" + os::getenv("STDLIB_IMPORTCFG"), f.name())
    let mutable out: [byte] = nil
    (out, err) = cmd.combined_output()
    if err == nil {
        log::fatalf("expected cmd/compile to fail")
    }
    let want_errs = ["7:9: declared and not used: n", "7:12: declared and not used: err"]
    let out_str = out as string
    for want in want_errs {
        if not strings::contains(out_str, want) {
            log::fatalf("failed to match %q\noutput: %q", want, out_str)
        }
    }
}

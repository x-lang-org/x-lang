// run
//x:build linux && !ppc64 && gc && cgo
// Copyright 2015 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.
// Test that a -B option is passed through when using both internal
// and external linking mode.

// X 0.0.1 — test/fixedbugs/issue10607.x
module main

import fmt
import os
import os.exec
import path.filepath

function main() {
    test("internal")
    test("external")
}

function test(linkmode: string) {
    let (out, err) = exec::command("go", "run", "-ldflags", "-B=0x12345678 -linkmode=" + linkmode, filepath::join("fixedbugs", "issue10607a.go")).combined_output()
    if err != nil {
        fmt::printf("BUG: linkmode=%s %v\n%s\n", linkmode, err, out)
        os::exit(1)
    }
}

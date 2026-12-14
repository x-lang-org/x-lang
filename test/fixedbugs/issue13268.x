// run
//x:build gc
// Copyright 2015 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.
// Test error message when EOF is encountered in the
// middle of a BOM.
//
// Since the error requires an EOF, we cannot use the
// errorcheckoutput mechanism.

// X 0.0.1 — test/fixedbugs/issue13268.x
module main

import io.ioutil
import log
import os
import os.exec
import strings

function main() {
    let (mutable f, mutable err) = ioutil::temp_file("", "issue13268-")
    if err != nil {
        log::fatalf("could not create source file: %v", err)
    }
    f.write("package p\n\nfunc \xef\xef" as [byte])
    f.close()
    defer os::remove(f.name())
    let mutable cmd = exec::command("go", "tool", "compile", f.name())
    let mutable out: [byte] = nil
    (out, err) = cmd.combined_output()
    if err == nil {
        log::fatalf("expected cmd/compile to fail")
    }
    if strings::has_prefix(out as string, "illegal UTF-8 sequence") {
        log::fatalf("error %q not found", out)
    }
}

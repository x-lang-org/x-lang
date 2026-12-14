// run
//x:build !js && !wasip1 && gc
// Copyright 2017 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// X 0.0.1 — test/fixedbugs/issue22660.x
module main

import bytes
import fmt
import log
import os
import os.exec
import path.filepath
import strings

function main() {
    let (mutable f, mutable err) = os::create_temp("", "issue22660.go")
    if err != nil {
        log::fatal(err)
    }
    f.close()
    defer os::remove(f.name())
    let path = filepath::join("users", "xxx", "go")
    let filename = filepath::join(path, "foo.go")
    let mutable src = bytes::Buffer {}
    fmt::fprintf(&src, "//line %s:1\n", filename)
    {
        let err = os::write_file(f.name(), src.bytes(), 0o660)
        if err != nil {
            log::fatal(err)
        }
    }
    let mutable out: [byte] = nil
    (out, err) = exec::command("go", "tool", "compile", "-p=p", fmt::sprintf("-trimpath=%s", path), f.name()).combined_output()
    if err == nil {
        log::fatalf("expected compiling %s to fail with syntax error", f.name())
    }
    if not strings::contains(out as string, (filepath::SEPARATOR as string) + filename) {
        log::fatalf("expected full path and filename (%s) in error message, got:\n%s", filename, out)
    }
}

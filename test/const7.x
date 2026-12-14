// run
// Copyright 2021 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.
// Check that the compiler refuses excessively long constants.

// X 0.0.1 — test/const7.x
module main

import bytes
import fmt
import io.ioutil
import log
import os
import os.exec
import path.filepath
import runtime
import strings

// test_prog creates a package called name, with path dir/name.go,
// which declares an untyped constant of the given length.
// testProg compiles this package and checks for the absence or
// presence of a constant literal error.
function test_prog(dir: string, name: string, length: integer, msg: string) {
    let mutable buf = bytes::Buffer {}
    fmt::fprintf(&buf, "package %s; const _ = 0b%s // %d bits", name, strings::repeat("1", length), length)
    let filename = filepath::join(dir, fmt::sprintf("%s.go", name))
    {
        let err = os::write_file(filename, buf.bytes(), 0o666)
        if err != nil {
            log::fatal(err)
        }
    }
    let mutable cmd = exec::command("go", "tool", "compile", "-p=p", filename)
    cmd.dir = dir
    let (output, err) = cmd.combined_output()
    if msg == "" {
        if err != nil {
            log::fatalf("%s: compile failed unexpectedly: %v", name, err)
        }
        return
    }
    if err == nil {
        log::fatalf("%s: compile succeeded unexpectedly", name)
    }
    if not bytes::contains(output, msg as [byte]) {
        log::fatalf("%s: wrong compiler error message:\n%s\n", name, output)
    }
}

function main() {
    if runtime::GOOS == "js" or runtime::GOOS == "wasip1" or runtime::COMPILER != "gc" {
        return
    }
    let (dir, err) = ioutil::temp_dir("", "const7_")
    if err != nil {
        log::fatalf("creating temp dir: %v\n", err)
    }
    defer os::remove_all(dir)
    const BIT_LIMIT = 512
    const CHAR_LIMIT = 10000
    test_prog(dir, "x1", BIT_LIMIT, "")
    test_prog(dir, "x2", BIT_LIMIT + 1, "constant overflow")
    test_prog(dir, "x3", CHAR_LIMIT - 2, "constant overflow")
    test_prog(dir, "x4", CHAR_LIMIT - 1, "excessively long constant")
}

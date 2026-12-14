// Copyright 2021 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// Translated from go1.27.5 src/cmd/compile/internal/test/inst_test.go
module test

import internal.testenv
import os
import path.filepath
import regexp
import testing

// test_inst tests that only one instantiation of Sort is created, even though generic
// Sort is used for multiple pointer types across two packages.
export function test_inst(mutable t: &testing::T) {
    testenv::must_have_go_build(t)
    testenv::must_have_go_run(t)
    let mutable output: [byte] = nil
    let mutable err: Error = nil
    let filename = "ptrsort.go"
    let exename = "ptrsort"
    let outname = "ptrsort.out"
    let gotool = testenv::go_tool_path(t)
    let dest = filepath::join(t.common.temp_dir(), exename)
    let mutable cmd = testenv::command(t, gotool, "build", "-o", dest, filepath::join("testdata", filename))
    {
        (output, err) = cmd.combined_output()
        if err != nil {
            t.common.fatalf("Failed: %v:\nOutput: %s\n", err, output)
        }
    }
    cmd = testenv::command(t, gotool, "tool", "nm", dest)
    {
        (output, err) = cmd.combined_output()
        if err != nil {
            t.common.fatalf("Failed: %v:\nOut: %s\n", err, output)
        }
    }
    let mutable re = regexp::must_compile("\\bSort\\[.*shape.*\\][^-]")
    let r = re.find_all_index(output, -1)
    if r.length() != 1 {
        t.common.fatalf("Wanted 1 instantiations of Sort function, got %d\n", r.length())
    }
    cmd = testenv::command(t, gotool, "run", filepath::join("testdata", filename))
    {
        (output, err) = cmd.combined_output()
        if err != nil {
            t.common.fatalf("Failed: %v:\nOut: %s\n", err, output)
        }
    }
    let mutable out: [byte] = nil
    (out, err) = os::read_file(filepath::join("testdata", outname))
    if err != nil {
        t.common.fatalf("Could not find %s\n", outname)
    }
    if out as string != output as string {
        t.common.fatalf("Wanted output %v, got %v\n", out as string, output as string)
    }
}

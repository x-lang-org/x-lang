// Copyright 2016 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.
// This program generates a test to verify that a program can be
// successfully linked even when there are very large text
// sections present.

// Translated from go1.27.5 src/cmd/link/linkbig_test.go
module main

import bytes
import fmt
import internal.buildcfg
import internal.testenv
import os
import testing

export function test_large_text(mutable t: &testing::T) {
    if testing::short() or (buildcfg::goarch != "ppc64le" and buildcfg::goarch != "ppc64" and buildcfg::goarch != "arm") {
        t.common.skipf("Skipping large text section test in short mode or on %s", buildcfg::goarch)
    }
    testenv::must_have_go_build(t)
    let mutable w = bytes::Buffer {}
    const FN = 4
    let tmpdir = t.common.temp_dir()
    {
        let err = os::write_file(tmpdir + "/go.mod", "module big_test\n" as [byte], 0o666)
        if err != nil {
            t.common.fatal(err)
        }
    }
    let inst_on_arch = { "ppc64": "\tMOVD\tR0,R3\n", "ppc64le": "\tMOVD\tR0,R3\n", "arm": "\tMOVW\tR0,R1\n" }
    let inst = inst_on_arch[buildcfg::goarch]
    {
        let mutable j = 0
        while j < FN {
            let testname = fmt::sprintf("bigfn%d", j)
            fmt::fprintf(&w, "TEXT ·%s(SB),$0\n", testname)
            {
                let mutable i = 0
                while i < 2200000 {
                    w.write_string(inst)
                    i += 1
                }
            }
            fmt::fprintf(&w, "\tRET\n")
            let err = os::write_file(tmpdir + "/" + testname + ".s", w.bytes(), 0o666)
            if err != nil {
                t.common.fatalf("can't write output: %v\n", err)
            }
            w.reset()
            j += 1
        }
    }
    fmt::fprintf(&w, "package main\n")
    fmt::fprintf(&w, "\nimport (\n")
    fmt::fprintf(&w, "\t\"os\"\n")
    fmt::fprintf(&w, "\t\"fmt\"\n")
    fmt::fprintf(&w, ")\n\n")
    {
        let mutable i = 0
        while i < FN {
            fmt::fprintf(&w, "func bigfn%d()\n", i)
            i += 1
        }
    }
    fmt::fprintf(&w, "\nfunc main() {\n")
    fmt::fprintf(&w, "\tif os.Getenv(\"LINKTESTARG\") != \"\" {\n")
    {
        let mutable i = 0
        while i < FN {
            fmt::fprintf(&w, "\t\tbigfn%d()\n", i)
            i += 1
        }
    }
    fmt::fprintf(&w, "\t}\n")
    fmt::fprintf(&w, "\tfmt.Printf(\"PASS\\n\")\n")
    fmt::fprintf(&w, "}")
    let mutable err = os::write_file(tmpdir + "/bigfn.go", w.bytes(), 0o666)
    if err != nil {
        t.common.fatalf("can't write output: %v\n", err)
    }
    let mutable cmd = go_cmd(t, "build", "-o", "bigtext")
    cmd.dir = tmpdir
    let mutable out: [byte] = nil
    (out, err) = cmd.combined_output()
    if err != nil {
        t.common.fatalf("Build failed for big text program with internal linking: %v, output: %s", err, out)
    }
    cmd = testenv::command(t, "./bigtext")
    cmd.dir = tmpdir
    (out, err) = cmd.combined_output()
    if err != nil {
        t.common.fatalf("Program built with internal linking failed to run with err %v, output: %s", err, out)
    }
    cmd = go_cmd(t, "build", "-o", "bigtext", "-ldflags", "-linkmode=external")
    cmd.dir = tmpdir
    (out, err) = cmd.combined_output()
    if err != nil {
        t.common.fatalf("Build failed for big text program with external linking: %v, output: %s", err, out)
    }
    cmd = testenv::command(t, "./bigtext")
    cmd.dir = tmpdir
    (out, err) = cmd.combined_output()
    if err != nil {
        t.common.fatalf("Program built with external linking failed to run with err %v, output: %s", err, out)
    }
}

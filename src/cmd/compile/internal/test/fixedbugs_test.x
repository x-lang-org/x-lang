// Copyright 2016 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// Translated from go1.27.5 src/cmd/compile/internal/test/fixedbugs_test.go
module test

import bytes
import internal.platform
import internal.testenv
import os
import path.filepath
import runtime
import strings
import testing

export struct T {
    x: [int64; 2],
    p: &byte,
}

//go:noinline
function make_t() -> T {
    return T {}
}

let mutable g = T {}

let mutable sink: any = nil

export function test_issue15854(mutable t: &testing::T) {
    {
        let mutable i = 0
        while i < 10000 {
            if g.x[0] != 0 {
                t.common.fatalf("g.x[0] clobbered with %x\n", g.x[0])
            }
            g = make_t()
            sink = ([byte])::with_length(1000)
            i += 1
        }
    }
}

export function test_issue15854b(mutable t: &testing::T) {
    const N = 10000
    let mutable a = ([T])::with_length(N)
    {
        let mutable i = 0
        while i < N {
            a = a.appending(make_t())
            sink = ([byte])::with_length(1000)
            i += 1
        }
    }
    for (i, v) in a {
        if v.x[0] != 0 {
            t.common.fatalf("a[%d].x[0] clobbered with %x\n", i, v.x[0])
        }
    }
}

// Test that the generated assembly has line numbers (Issue #16214).
export function test_issue16214(mutable t: &testing::T) {
    testenv::must_have_go_build(t)
    let dir = t.common.temp_dir()
    let src = filepath::join(dir, "x.go")
    let mutable err = os::write_file(src, issue16214src as [byte], 0o644)
    if err != nil {
        t.common.fatalf("could not write file: %v", err)
    }
    let mutable cmd = testenv::command(t, testenv::go_tool_path(t), "tool", "compile", "-p=main", "-S", "-o", filepath::join(dir, "out.o"), src)
    let mutable out: [byte] = nil
    (out, err) = cmd.combined_output()
    if err != nil {
        t.common.fatalf("go tool compile: %v\n%s", err, out)
    }
    if strings::contains(out as string, "unknown line number") {
        t.common.errorf("line number missing in assembly:\n%s", out)
    }
}

let issue16214src = "\npackage main\n\nfunc Mod32(x uint32) uint32 {\n\treturn x % 3 // frontend rewrites it as HMUL with 2863311531, the LITERAL node has unknown Pos\n}\n"

// Test that building and running a program with -race -gcflags='all=-N -l'
// does not crash. This is a regression test for #77597 where generic functions
// from NoRaceFunc packages (like internal/runtime/atomic) were incorrectly
// getting racefuncenter/racefuncexit instrumentation when instantiated in
// other packages with optimizations disabled.
export function test_issue77597(mutable t: &testing::T) {
    if not platform::race_detector_supported(runtime::GOOS, runtime::GOARCH) {
        t.common.skipf("race detector not supported on %s/%s", runtime::GOOS, runtime::GOARCH)
    }
    testenv::must_have_go_build(t)
    testenv::must_have_go_run(t)
    testenv::must_have_cgo(t)
    let dir = t.common.temp_dir()
    let src = filepath::join(dir, "main.go")
    let mutable err = os::write_file(src, issue77597src as [byte], 0o644)
    if err != nil {
        t.common.fatalf("could not write file: %v", err)
    }
    let mutable cmd = testenv::command(t, testenv::go_tool_path(t), "run", "-race", "-gcflags=all=-N -l", src)
    let mutable out: [byte] = nil
    (out, err) = cmd.combined_output()
    if err != nil {
        let unsupported_vma = "unsupported VMA range" as [byte]
        if bytes::contains(out, unsupported_vma) {
            t.common.skipf("skipped due to unsupported VMA on %s/%s", runtime::GOOS, runtime::GOARCH)
        } else {
            t.common.fatalf("program failed: %v\n%s", err, out)
        }
    }
}

let issue77597src = "\npackage main\n\nimport \"fmt\"\n\nfunc main() {\n\tfmt.Println(\"OK\")\n}\n"

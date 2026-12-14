// Copyright 2026 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// Translated from go1.27.5 src/cmd/compile/internal/test/issue_81478_test.go
module test

import internal.platform
import internal.testenv
import os
import path.filepath
import runtime
import strings
import testing

// Test that compiler-generated wrappers that end in a tail call still tell the
// race detector that the wrapper has returned. This is a regression test for
// #81478, where the missing racefuncexit call made every wrapper call leak an
// entry in the race detector's shadow stack, which in turn made later
// synchronization operations dramatically slower.
export function test_issue81478(mutable t: &testing::T) {
    if not platform::race_detector_supported(runtime::GOOS, runtime::GOARCH) {
        t.common.skipf("race detector not supported on %s/%s", runtime::GOOS, runtime::GOARCH)
    }
    testenv::must_have_go_build(t)
    let dir = t.common.temp_dir()
    let src = filepath::join(dir, "x.go")
    {
        let err = os::write_file(src, issue81478src as [byte], 0o644)
        if err != nil {
            t.common.fatalf("could not write file: %v", err)
        }
    }
    let mutable cmd = testenv::command(t, testenv::go_tool_path(t), "tool", "compile", "-race", "-p=main", "-S", "-o", filepath::join(dir, "x.o"), src)
    let (out, err) = cmd.combined_output()
    if err != nil {
        t.common.fatalf("compile failed: %v\n%s", err, out)
    }
    for wrapper in ["main.(*W).F", "main.(*S).G"] {
        let (body, ok) = func_body(out as string, wrapper)
        if not ok {
            t.common.errorf("no assembly found for %s", wrapper)
            continue
        }
        let enter = strings::count(body, "runtime.racefuncenter")
        let exit = strings::count(body, "runtime.racefuncexit")
        if enter == 0 {
            t.common.errorf("%s: not instrumented for the race detector\n%s", wrapper, body)
        } else if enter != exit {
            t.common.errorf("%s: unbalanced race instrumentation: %d racefuncenter, %d racefuncexit\n%s", wrapper, enter, exit, body)
        }
    }
}

// func_body returns the part of the -S output that belongs to the symbol fn:
// its header line plus the indented instruction and relocation lines below it.
function func_body(out: string, fn: string) -> (string, boolean) {
    let lines = strings::split(out, "\n")
    for (i, line) in lines {
        if not strings::has_prefix(line, fn + " STEXT") {
            continue
        }
        let mutable end = i + 1
        while end < lines.length() and strings::has_prefix(lines[end], "\t") {
            end += 1
        }
        return (strings::join(lines[i..<end], "\n"), true)
    }
    return ("", false)
}

let issue81478src = "\npackage main\n\ntype I interface{ F() }\n\ntype T struct{ n int }\n\nfunc (t *T) F() { t.n++ }\n\n//go:noinline\nfunc (t *T) G() { t.n++ }\n\n// W.F is a wrapper around an embedded interface method.\ntype W struct{ I }\n\n// S.G is a wrapper around an embedded pointer's method.\ntype S struct{ *T }\n\nvar _ I = &W{}\nvar _ = (&S{}).G\n\nfunc main() {}\n"

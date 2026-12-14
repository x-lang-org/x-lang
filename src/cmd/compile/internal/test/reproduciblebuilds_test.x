// Copyright 2017 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// Translated from go1.27.5 src/cmd/compile/internal/test/reproduciblebuilds_test.go
module test

import bytes
import internal.testenv
import os
import path.filepath
import testing

export function test_reproducible_builds(mutable t: &testing::T) {
    let tests = ["issue20272.go", "issue27013.go", "issue30202.go"]
    testenv::must_have_go_build(t)
    let mutable iters = 10
    if testing::short() {
        iters = 4
    }
    t.parallel()
    for test in tests {
        t.run(test, function(mutable t: &testing::T) {
            t.parallel()
            let mutable want: [byte] = nil
            let (mutable tmp, err) = os::create_temp("", "")
            if err != nil {
                t.common.fatalf("temp file creation failed: %v", err)
            }
            defer os::remove(tmp.name())
            defer tmp.close()
            {
                let mutable i = 0
                while i < iters {
                    let (out, mutable err) = testenv::command(t, testenv::go_tool_path(t), "tool", "compile", "-p=p", "-c", "2", "-o", tmp.name(), filepath::join("testdata", "reproducible", test)).combined_output()
                    if err != nil {
                        t.common.fatalf("failed to compile: %v\n%s", err, out)
                    }
                    let mutable obj: [byte] = nil
                    (obj, err) = os::read_file(tmp.name())
                    if err != nil {
                        t.common.fatalf("failed to read object file: %v", err)
                    }
                    if i == 0 {
                        want = obj
                    } else {
                        if not bytes::equal(want, obj) {
                            t.common.fatalf("builds produced different output after %d iters (%d bytes vs %d bytes)", i, want.length(), obj.length())
                        }
                    }
                    i += 1
                }
            }
        })
    }
}

export function test_issue38068(mutable t: &testing::T) {
    testenv::must_have_go_build(t)
    t.parallel()
    let mutable scenarios: [struct { tag: string, args: string, libpath: string }] = [struct { tag: string, args: string, libpath: string } { tag: "serial", args: "-c=1" }, struct { tag: string, args: string, libpath: string } { tag: "concurrent", args: "-c=2" }]
    let tmpdir = t.common.temp_dir()
    let src = filepath::join("testdata", "reproducible", "issue38068.go")
    for i in 0..<scenarios.length() {
        let mutable s = &scenarios[i]
        s.libpath = filepath::join(tmpdir, s.tag + ".a")
        let mutable cmd = testenv::command(t, testenv::go_tool_path(t), "tool", "compile", "-p=issue38068", "-buildid=", s.args, "-o", s.libpath, src)
        let (out, err) = cmd.combined_output()
        if err != nil {
            t.common.fatalf("%v: %v:\n%s", cmd.args, err, out)
        }
    }
    let read_bytes = function(fn: string) -> [byte] {
        let (payload, err) = os::read_file(fn)
        if err != nil {
            t.common.fatalf("failed to read executable '%s': %v", fn, err)
        }
        return payload
    }
    let b1 = read_bytes(scenarios[0].libpath)
    let b2 = read_bytes(scenarios[1].libpath)
    if not bytes::equal(b1, b2) {
        t.common.fatalf("concurrent and serial builds produced different output")
    }
}

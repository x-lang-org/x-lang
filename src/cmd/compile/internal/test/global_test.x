// Copyright 2015 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// Translated from go1.27.5 src/cmd/compile/internal/test/global_test.go
module test

import bytes
import internal.testenv
import os
import path.filepath
import strings
import testing

// Make sure "hello world" does not link in all the
// fmt.scanf routines. See issue 6853.
export function test_scanf_removal(mutable t: &testing::T) {
    testenv::must_have_go_build(t)
    t.parallel()
    let dir = t.common.temp_dir()
    let src = filepath::join(dir, "test.go")
    let (mutable f, mutable err) = os::create(src)
    if err != nil {
        t.common.fatalf("could not create source file: %v", err)
    }
    f.write("\npackage main\nimport \"fmt\"\nfunc main() {\n\tfmt.Println(\"hello world\")\n}\n" as [byte])
    f.close()
    let dst = filepath::join(dir, "test")
    let mutable cmd = testenv::command(t, testenv::go_tool_path(t), "build", "-o", dst, src)
    let mutable out: [byte] = nil
    (out, err) = cmd.combined_output()
    if err != nil {
        t.common.fatalf("could not build target: %v\n%s", err, out)
    }
    cmd = testenv::command(t, testenv::go_tool_path(t), "tool", "nm", dst)
    (out, err) = cmd.combined_output()
    if err != nil {
        t.common.fatalf("could not read target: %v", err)
    }
    if bytes::contains(out, "scanInt" as [byte]) {
        t.common.fatalf("scanf code not removed from helloworld")
    }
}

// Make sure -S prints assembly code. See issue 14515.
export function test_dash_s(mutable t: &testing::T) {
    testenv::must_have_go_build(t)
    t.parallel()
    let dir = t.common.temp_dir()
    let src = filepath::join(dir, "test.go")
    let (mutable f, mutable err) = os::create(src)
    if err != nil {
        t.common.fatalf("could not create source file: %v", err)
    }
    f.write("\npackage main\nimport \"fmt\"\nfunc main() {\n\tfmt.Println(\"hello world\")\n}\n" as [byte])
    f.close()
    let mutable cmd = testenv::command(t, testenv::go_tool_path(t), "build", "-gcflags", "-S", "-o", filepath::join(dir, "test"), src)
    let mutable out: [byte] = nil
    (out, err) = cmd.combined_output()
    if err != nil {
        t.common.fatalf("could not build target: %v\n%s", err, out)
    }
    let patterns = ["\tTEXT\t", "\tFUNCDATA\t", "\tPCDATA\t"]
    let outstr = out as string
    for p in patterns {
        if not strings::contains(outstr, p) {
            println(outstr)
            panic("can't find pattern " + p)
        }
    }
}

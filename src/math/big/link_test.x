// Copyright 2020 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// Translated from go1.27.5 src/math/big/link_test.go
module big

import bytes
import internal.testenv
import os
import os.exec
import path.filepath
import testing
import unsafe as _

//go:linkname test_linker_gc math/big.TestLinkerGC
// Tests that the linker is able to remove references to Float, Rat,
// and Int if unused (notably, not used by init).
export function test_linker_gc(mutable t: &testing::T) {
    if testing::short() {
        t.skip("skipping in short mode")
    }
    t.parallel()
    let tmp = t.temp_dir()
    let go_bin = testenv::go_tool_path(t)
    let go_file = filepath::join(tmp, "x.go")
    let file = "package main\nimport _ \"math/big\"\nfunc main() {}\n" as [byte]
    {
        let err = os::write_file(go_file, file, 0o644)
        if err != nil {
            t.fatal(err)
        }
    }
    let mutable cmd = exec::command(go_bin, "build", "-o", "x.exe", "x.go")
    cmd.dir = tmp
    {
        let (out, err) = cmd.combined_output()
        if err != nil {
            t.fatalf("compile: %v, %s", err, out)
        }
    }
    cmd = exec::command(go_bin, "tool", "nm", "x.exe")
    cmd.dir = tmp
    let (nm, err) = cmd.combined_output()
    if err != nil {
        t.fatalf("nm: %v, %s", err, nm)
    }
    const WANT = "runtime.main"
    if not bytes::contains(nm, WANT as [byte]) {
        t.errorf("expected symbol %q not found", WANT)
    }
    let bad = ["math/big.(*Float)", "math/big.(*Rat)", "math/big.(*Int)"]
    for sym in bad {
        if bytes::contains(nm, sym as [byte]) {
            t.errorf("unexpected symbol %q found", sym)
        }
    }
    if t.failed() {
        t.logf("Got: %s", nm)
    }
}

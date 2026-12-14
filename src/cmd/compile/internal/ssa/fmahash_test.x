// Copyright 2022 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// Translated from go1.27.5 src/cmd/compile/internal/ssa/fmahash_test.go
module ssa_test

import internal.testenv
import path.filepath
import regexp
import runtime
import testing
import unsafe as _

//go:linkname test_fma_hash cmd/compile/internal/ssa.TestFmaHash
// test_fma_hash checks that the hash-test machinery works properly for a single case.
// It also runs ssa/check and gccheck to be sure that those are checked at least a
// little in each run.bash.  It does not check or run the generated code.
// The test file is however a useful example of fused-vs-cascaded multiply-add.
export function test_fma_hash(mutable t: &testing::T) {
    when runtime::GOOS is {
        "linux" | "darwin" => {
        }
        _ => {
            t.skipf("Slow test, usually avoid it, os=%s not linux or darwin", runtime::GOOS)
        }
    }
    when runtime::GOARCH is {
        "amd64" | "arm64" => {
        }
        _ => {
            t.skipf("Slow test, usually avoid it, arch=%s not amd64 or arm64", runtime::GOARCH)
        }
    }
    testenv::must_have_go_build(t)
    let gocmd = testenv::go_tool_path(t)
    let tmpdir = t.temp_dir()
    let source = filepath::join("testdata", "fma.go")
    let output = filepath::join(tmpdir, "fma.exe")
    let mutable cmd = testenv::command(t, gocmd, "build", "-o", output, source)
    cmd.env = cmd.env.appending_all(["GOCOMPILEDEBUG=fmahash=1/0", "GOOS=linux", "GOARCH=arm64", "HOME=" + tmpdir])
    t.logf("%v", cmd)
    t.logf("%v", cmd.env)
    let (b, e) = cmd.combined_output()
    if e != nil {
        t.errorf("build failed: %v\n%s", e, b)
    }
    let s = b as string
    let re = "fmahash(0?) triggered .*fma.go:29:..;.*fma.go:18:.."
    let mutable match = regexp::must_compile(re)
    if not match.match_string(s) {
        t.errorf("Expected to match '%s' with \n-----\n%s-----", re, s)
    }
}

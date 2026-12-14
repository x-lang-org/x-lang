// Copyright 2022 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// Translated from go1.27.5 src/runtime/lockrank_test.go
module runtime_test

import bytes
import internal.testenv
import os
import os.exec
import testing
import unsafe as _

//go:linkname test_lock_rank_generated runtime.TestLockRankGenerated
// Test that the generated code for the lock rank graph is up-to-date.
export function test_lock_rank_generated(mutable t: &testing::T) {
    testenv::must_have_go_run(t)
    let mutable cmd = testenv::clean_cmd_env(testenv::command(t, testenv::go_tool_path(t), "run", "mklockrank.go"))
    let (want, mutable err) = cmd.output()
    if err != nil {
        {
            let (ee, ok) = try_as<&exec::ExitError>(err)
            if ok and ee.stderr.length() > 0 {
                t.fatalf("%v: %v\n%s", cmd, err, ee.stderr)
            }
        }
        t.fatalf("%v: %v", cmd, err)
    }
    let mutable got: [byte] = nil
    (got, err) = os::read_file("lockrank.go")
    if err != nil {
        t.fatal(err)
    }
    if not bytes::equal(want, got) {
        t.fatalf("lockrank.go is out of date. Please run go generate.")
    }
}

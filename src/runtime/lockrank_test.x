// Copyright 2022 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// X 0.0.1 — src/runtime/lockrank_test.x
module runtime_test

import bytes
import internal.testenv
import os
import os.exec
import testing

// Test that the generated code for the lock rank graph is up-to-date.
export function test_lock_rank_generated(mutable t: &testing::T) {
    testenv::must_have_go_run(t)
    let mutable cmd = testenv::clean_cmd_env(testenv::command(t, testenv::go_tool_path(t), "run", "mklockrank.x"))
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
    let (got, _re_0_1) = os::read_file("lockrank.x")
    err = _re_0_1
    if err != nil {
        t.fatal(err)
    }
    if not bytes::equal(want, got) {
        t.fatalf("lockrank.x is out of date. Please run go generate.")
    }
}

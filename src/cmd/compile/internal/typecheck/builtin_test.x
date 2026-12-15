// Copyright 2016 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// X 0.0.2 — src/cmd/compile/internal/typecheck/builtin_test.x
module typecheck

import bytes
import internal.testenv
import os
import testing

export function test_builtin(mutable t: &testing::T) {
    testenv::must_have_go_run(t)
    t.parallel()
    let (old, mutable err) = os::read_file("builtin.go")
    if err != nil {
        t.fatal(err)
    }
    let (new, _re_0_1) = testenv::command(t, testenv::go_tool_path(t), "run", "mkbuiltin.go", "-stdout").output()
    err = _re_0_1
    if err != nil {
        t.fatal(err)
    }
    if not bytes::equal(old, new) {
        t.fatal("builtin.go out of date; run mkbuiltin.go")
    }
}

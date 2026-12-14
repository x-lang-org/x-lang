// Copyright 2016 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// Translated from go1.27.5 src/cmd/compile/internal/typecheck/builtin_test.go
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
        t.common.fatal(err)
    }
    let mutable new: [byte] = nil
    (new, err) = testenv::command(t, testenv::go_tool_path(t), "run", "mkbuiltin.go", "-stdout").output()
    if err != nil {
        t.common.fatal(err)
    }
    if not bytes::equal(old, new) {
        t.common.fatal("builtin.go out of date; run mkbuiltin.go")
    }
}

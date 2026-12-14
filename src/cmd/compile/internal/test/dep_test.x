// Copyright 2019 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// Translated from go1.27.5 src/cmd/compile/internal/test/dep_test.go
module test

import internal.testenv
import strings
import testing

export function test_deps(mutable t: &testing::T) {
    let (out, err) = testenv::command(t, testenv::go_tool_path(t), "list", "-f", "{{.Deps}}", "cmd/compile/internal/gc").output()
    if err != nil {
        t.common.fatal(err)
    }
    for dep in strings::fields(strings::trim(out as string, "[]")) {
        when dep is {
            "go/build" | "go/scanner" => {
            }
        }
    }
}

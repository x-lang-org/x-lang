// Copyright 2022 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// Translated from go1.27.5 src/go/doc/comment/std_test.go
module comment

import internal.diff
import internal.testenv
import slices
import strings
import testing

export function test_std(mutable t: &testing::T) {
    let mutable cmd = testenv::command(t, testenv::go_tool_path(t), "list", "std")
    cmd.env = cmd.environ().appending("GOEXPERIMENT=none")
    let (out, err) = cmd.combined_output()
    if err != nil {
        t.common.fatalf("%v\n%s", err, out)
    }
    let mutable list: [string] = nil
    for pkg in strings::fields(out as string) {
        if not strings::contains(pkg, "/") {
            list = list.appending(pkg)
        }
    }
    slices::sort(list)
    let have = strings::join(std_pkgs, "\n") + "\n"
    let want = strings::join(list, "\n") + "\n"
    if have != want {
        t.common.errorf("stdPkgs is out of date: regenerate with 'go generate'\n%s", diff::diff("stdPkgs", have as [byte], "want", want as [byte]))
    }
}

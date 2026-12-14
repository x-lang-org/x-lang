// Copyright 2018 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// Translated from go1.27.5 src/cmd/go/help_test.go
module main_test

import flag
import go.format
import internal.diff
import internal.testenv
import os
import strings
import testing

let fix_docs = flag::bool("fixdocs", false, "if true, update alldocs.go")

export function test_docs_up_to_date(mutable t: &testing::T) {
    testenv::must_have_go_build(t)
    if not (*fix_docs) {
        t.parallel()
    }
    let mutable cmd = testenv::command(t, test_go, "help", "documentation")
    cmd.env = cmd.environ().appending("GO111MODULE=")
    cmd.stderr = &strings::Builder {}
    let (out, mutable err) = cmd.output()
    if err != nil {
        t.common.fatalf("%v: %v\n%s", cmd, err, cmd.stderr)
    }
    let mutable alldocs: [byte] = nil
    (alldocs, err) = format::source(out)
    if err != nil {
        t.common.fatalf("format.Source($(%v)): %v", cmd, err)
    }
    const SRC_PATH = "alldocs.go"
    let mutable old: [byte] = nil
    (old, err) = os::read_file(SRC_PATH)
    if err != nil {
        t.common.fatalf("error reading %s: %v", SRC_PATH, err)
    }
    let diff = diff::diff(SRC_PATH, old, "go help documentation | gofmt", alldocs)
    if diff == nil {
        t.common.logf("%s is up to date.", SRC_PATH)
        return
    }
    if *fix_docs {
        {
            let err = os::write_file(SRC_PATH, alldocs, 0o666)
            if err != nil {
                t.common.fatal(err)
            }
        }
        t.common.logf("wrote %d bytes to %s", alldocs.length(), SRC_PATH)
    } else {
        t.common.logf("\n%s", diff)
        t.common.errorf("%s is stale. To update, run 'go generate cmd/go'.", SRC_PATH)
    }
}

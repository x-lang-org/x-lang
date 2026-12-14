// Copyright 2023 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// Translated from go1.27.5 src/cmd/relnote/relnote_test.go
module main

import flag
import internal.testenv
import io.fs
import os
import path.filepath
import testing
import "golang.org/x/build/relnote"

let flag_check = flag::bool("check", false, "run API release note checks")

// Check that each file in api/next has corresponding release note files in doc/next.
export function test_check_api_fragments(mutable t: &testing::T) {
    if not (*flag_check) {
        t.common.skip("-check not specified")
    }
    let root = testenv::goroot(t)
    let root_fs = os::dir_fs(root)
    let (files, err) = fs::glob(root_fs, "api/next/*.txt")
    if err != nil {
        t.common.fatal(err)
    }
    t.common.logf("checking release notes for %d files in api/next", files.length())
    let doc_fs = os::dir_fs(filepath::join(root, "doc", "next"))
    for api_file in files {
        {
            let err = relnote::check_api_file(root_fs, api_file, doc_fs, "doc/next")
            if err != nil {
                t.common.errorf("%s: %v", api_file, err)
            }
        }
    }
}

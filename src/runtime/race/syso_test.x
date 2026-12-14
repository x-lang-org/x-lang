// Copyright 2020 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.
//go:build race

// Translated from go1.27.5 src/runtime/race/syso_test.go
module race

import bytes
import os.exec
import path.filepath
import runtime
import testing
import unsafe as _

//go:linkname test_issue37485 runtime/race.TestIssue37485
export function test_issue37485(mutable t: &testing::T) {
    let (files, err) = filepath::glob("./*.syso")
    if err != nil {
        t.fatalf("can't find syso files: %s", err)
    }
    for f in files {
        let mutable cmd = exec::command(filepath::join(runtime::goroot(), "bin", "go"), "tool", "nm", f)
        let (res, err) = cmd.combined_output()
        if err != nil {
            t.errorf("nm of %s failed: %s", f, err)
            continue
        }
        if bytes::contains(res, "getauxval" as [byte]) {
            t.errorf("%s contains getauxval", f)
        }
    }
}

// Copyright 2025 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// Translated from go1.27.5 src/runtime/gomaxprocs_windows_test.go
module runtime_test

import strings
import testing
import unsafe as _

//go:linkname test_gomaxprocs_update runtime.TestGOMAXPROCSUpdate
export function test_gomaxprocs_update(mutable t: &testing::T) {
    if testing::short() {
        t.skip("skipping test: long sleeps")
    }
    let got = run_test_prog(t, "testprog", "WindowsUpdateGOMAXPROCS")
    if strings::contains(got, "SKIP") {
        t.skip(got)
    }
    if not strings::contains(got, "OK") {
        t.fatalf("output got %q want OK", got)
    }
}

//go:linkname test_cgroup_gomaxprocs_dont_update runtime.TestCgroupGOMAXPROCSDontUpdate
export function test_cgroup_gomaxprocs_dont_update(mutable t: &testing::T) {
    if testing::short() {
        t.skip("skipping test: long sleeps")
    }
    for v in ["GOMAXPROCS=4", "GODEBUG=updatemaxprocs=0"] {
        t.run(v, function(mutable t: &testing::T) {
            let got = run_test_prog(t, "testprog", "WindowsDontUpdateGOMAXPROCS", v)
            if strings::contains(got, "SKIP") {
                t.skip(got)
            }
            if not strings::contains(got, "OK") {
                t.fatalf("output got %q want OK", got)
            }
        })
    }
}

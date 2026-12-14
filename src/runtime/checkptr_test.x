// Copyright 2020 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// Translated from go1.27.5 src/runtime/checkptr_test.go
module runtime_test

import internal.testenv
import os.exec
import strings
import testing
import unsafe as _

//go:linkname test_check_ptr runtime.TestCheckPtr
export function test_check_ptr(mutable t: &testing::T) {
    if testing::short() {
        t.skip("skipping test in -short mode")
    }
    t.parallel()
    testenv::must_have_go_run(t)
    let (exe, err) = build_test_prog(t, "testprog", "-gcflags=all=-d=checkptr=1")
    if err != nil {
        t.fatal(err)
    }
    let test_cases: [struct { cmd: string, want: string }] = [
        struct { cmd: string, want: string } { cmd: "CheckPtrAlignmentPtr", want: "fatal error: checkptr: misaligned pointer conversion\n" },
        struct { cmd: string, want: string } { cmd: "CheckPtrAlignmentNoPtr", want: "" },
        struct { cmd: string, want: string } { cmd: "CheckPtrAlignmentNilPtr", want: "" },
        struct { cmd: string, want: string } { cmd: "CheckPtrArithmetic", want: "fatal error: checkptr: pointer arithmetic result points to invalid allocation\n" },
        struct { cmd: string, want: string } { cmd: "CheckPtrArithmetic2", want: "fatal error: checkptr: pointer arithmetic result points to invalid allocation\n" },
        struct { cmd: string, want: string } { cmd: "CheckPtrArithmeticUnsafeAdd", want: "fatal error: checkptr: pointer arithmetic result points to invalid allocation\n" },
        struct { cmd: string, want: string } { cmd: "CheckPtrSize", want: "fatal error: checkptr: converted pointer straddles multiple allocations\n" },
        struct { cmd: string, want: string } { cmd: "CheckPtrSmall", want: "fatal error: checkptr: pointer arithmetic computed bad pointer value\n" },
        struct { cmd: string, want: string } { cmd: "CheckPtrSliceOK", want: "" },
        struct { cmd: string, want: string } { cmd: "CheckPtrSliceFail", want: "fatal error: checkptr: unsafe.Slice result straddles multiple allocations\n" },
        struct { cmd: string, want: string } { cmd: "CheckPtrStringOK", want: "" },
        struct { cmd: string, want: string } { cmd: "CheckPtrStringFail", want: "fatal error: checkptr: unsafe.String result straddles multiple allocations\n" }
    ]
    for tc in test_cases {
        t.run(tc.cmd, function(mutable t: &testing::T) {
            t.parallel()
            let (got, err) = testenv::clean_cmd_env(exec::command(exe, tc.cmd)).combined_output()
            if err != nil {
                t.log(err)
            }
            if tc.want == "" {
                if got.length() > 0 {
                    t.errorf("output:\n%s\nwant no output", got)
                }
                return
            }
            if not strings::has_prefix(got as string, tc.want) {
                t.errorf("output:\n%s\n\nwant output starting with: %s", got, tc.want)
            }
        })
    }
}

//go:linkname test_check_ptr2 runtime.TestCheckPtr2
export function test_check_ptr2(mutable t: &testing::T) {
    if testing::short() {
        t.skip("skipping test in -short mode")
    }
    t.parallel()
    testenv::must_have_go_run(t)
    let (exe, err) = build_test_prog(t, "testprog", "-gcflags=all=-d=checkptr=2")
    if err != nil {
        t.fatal(err)
    }
    let test_cases: [struct { cmd: string, want: string }] = [struct { cmd: string, want: string } { cmd: "CheckPtrAlignmentNested", want: "fatal error: checkptr: converted pointer straddles multiple allocations\n" }]
    for tc in test_cases {
        t.run(tc.cmd, function(mutable t: &testing::T) {
            t.parallel()
            let (got, err) = testenv::clean_cmd_env(exec::command(exe, tc.cmd)).combined_output()
            if err != nil {
                t.log(err)
            }
            if tc.want == "" {
                if got.length() > 0 {
                    t.errorf("output:\n%s\nwant no output", got)
                }
                return
            }
            if not strings::has_prefix(got as string, tc.want) {
                t.errorf("output:\n%s\n\nwant output starting with: %s", got, tc.want)
            }
        })
    }
}

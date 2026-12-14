// Copyright 2023 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// Translated from go1.27.5 src/cmd/cgo/internal/test/callback_windows.go
module cgotest

import "C" as c
import internal.testenv
import reflect
import runtime
import strings
import testing
import unsafe

// Test that the stack can be unwound through a call out and call back
// into Go.
function test_callback_callers_seh(mutable t: &testing::T) {
    testenv::skip_if_optimization_off(t)
    if runtime::COMPILER != "gc" {
        t.common.skip("skipping for non-gc toolchain")
    }
    if runtime::GOARCH != "amd64" {
        t.common.skip("skipping on non-amd64")
    }
    let want = [
        "test._Cfunc_backtrace", "test.testCallbackCallersSEH.func1.1", "test.goCallback",
        "test._Cfunc_callback", "test.nestedCall.func1", "test.testCallbackCallersSEH",
        "test.TestCallbackCallersSEH"
    ]
    let mutable pc = ([uintptr])::with_length(100)
    let mutable n = 0
    nested_call(function() {
        n = c::backtrace(c::dword(pc.length()), (*c::pvoid)((&pc[0]) as unsafe::Pointer)) as integer
    })
    let mutable got = ([string])::with_capacity(n)
    {
        let mutable i = 0
        while i < n {
            let mutable f = runtime::func_for_pc(pc[i] - 1)
            if f == nil {
                i += 1
                continue
            }
            let mutable fname = f.name()
            when fname is {
                "goCallback" => {
                    i += 1
                    continue
                }
            }
            fname = strings::trim_prefix(fname, "cmd/cgo/internal/")
            if not strings::has_prefix(fname, "test.") {
                i += 1
                continue
            }
            got = got.appending(fname)
            i += 1
        }
    }
    if not reflect::deep_equal(want, got) {
        t.common.errorf("incorrect backtrace:\nwant:\t%v\ngot:\t%v", want, got)
    }
}

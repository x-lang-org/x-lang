// Copyright 2022 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// Translated from go1.27.5 src/runtime/start_line_test.go
module runtime_test

import fmt
import internal.testenv
import runtime
import testing

function normal_func() -> integer {
    return caller_start_line(false)
}

function multiline_declaration_func() -> integer {
    return multiline_declaration_func1(0, 0, 0)
}

//go:noinline
function multiline_declaration_func1(a: integer, b: integer, c: integer) -> integer {
    return caller_start_line(false)
}

function blank_lines_func() -> integer {
    return caller_start_line(false)
}

function inline_func() -> integer {
    return inline_func1()
}

function inline_func1() -> integer {
    return caller_start_line(true)
}

let mutable closure_fn: () -> integer = nil

function normal_closure() -> integer {
    closure_fn = function() -> integer {
        return caller_start_line(false)
    }
    return closure_fn()
}

function inline_closure() -> integer {
    return function() -> integer {
        return caller_start_line(true)
    }()
}

export function test_start_line(mutable t: &testing::T) {
    testenv::skip_if_optimization_off(t)
    let test_cases: [struct { name: string, fn: () -> integer, want: integer }] = [
        struct { name: string, fn: () -> integer, want: integer } { name: "normal", fn: normal_func, want: 21 },
        struct { name: string, fn: () -> integer, want: integer } { name: "multiline-declaration", fn: multiline_declaration_func, want: 30 },
        struct { name: string, fn: () -> integer, want: integer } { name: "blank-lines", fn: blank_lines_func, want: 35 },
        struct { name: string, fn: () -> integer, want: integer } { name: "inline", fn: inline_func, want: 49 },
        struct { name: string, fn: () -> integer, want: integer } { name: "normal-closure", fn: normal_closure, want: 57 },
        struct { name: string, fn: () -> integer, want: integer } { name: "inline-closure", fn: inline_closure, want: 64 }
    ]
    for tc in test_cases {
        t.run(tc.name, function(mutable t: &testing::T) {
            let got = tc.fn()
            if got != tc.want {
                t.common.errorf("start line got %d want %d", got, tc.want)
            }
        })
    }
}

//go:noinline
function caller_start_line(want_inlined: boolean) -> integer {
    let pcs: [uintptr; 1] = ([uintptr; 1])::zero()
    let n = runtime::callers(2, pcs[..])
    if n != 1 {
        panic(fmt::sprintf("no caller of callerStartLine? n = %d", n))
    }
    let mutable frames = runtime::callers_frames(pcs[..])
    let (mutable frame, _) = frames.next()
    let inlined = frame.func == nil
    if want_inlined != inlined {
        panic(fmt::sprintf("caller %s inlined got %v want %v", frame.function, inlined, want_inlined))
    }
    return runtime::frame_start_line(&frame)
}

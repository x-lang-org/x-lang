// Copyright 2009 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// Translated from go1.27.5 src/cmd/compile/internal/base/base.go
module base

import os

let mutable at_exit_funcs: [() -> unit] = nil

export function at_exit(f: () -> unit) {
    at_exit_funcs = at_exit_funcs.appending(f)
}

export function exit(code: integer) {
    {
        let mutable i = at_exit_funcs.length() - 1
        while i >= 0 {
            let f = at_exit_funcs[i]
            at_exit_funcs = at_exit_funcs[..<i]
            f()
            i -= 1
        }
    }
    os::exit(code)
}

// To enable tracing support (-t flag), set EnableTrace to true.
export const ENABLE_TRACE = false

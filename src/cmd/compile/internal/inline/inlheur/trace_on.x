// Copyright 2023 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.
//go:build debugtrace

// Translated from go1.27.5 src/cmd/compile/internal/inline/inlheur/trace_on.go
module inlheur

import os
import strconv

let debug_trace = 0

function enable_debug_trace(x: integer) {
    debug_trace = x
}

function enable_debug_trace_if_env() {
    let mutable v = os::getenv("DEBUG_TRACE_INLHEUR")
    if v == "" {
        return
    }
    if v[0] == '*' {
        if not unit_testing() {
            return
        }
        v = v[1..]
    }
    let (i, err) = strconv::atoi(v)
    if err != nil {
        return
    }
    debug_trace = i
}

function disable_debug_trace() {
    debug_trace = 0
}

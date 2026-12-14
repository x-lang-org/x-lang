// Copyright 2023 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.
//go:build !debugtrace

// Translated from go1.27.5 src/cmd/compile/internal/inline/inlheur/trace_off.go
module inlheur

const DEBUG_TRACE = 0

function enable_debug_trace(x: integer) {
}

function enable_debug_trace_if_env() {
}

function disable_debug_trace() {
}

// Copyright 2022 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.
// Package startlinetest contains helpers for runtime_test.TestStartLineAsm.

// Translated from go1.27.5 src/internal/runtime/startlinetest/func_amd64.go
module startlinetest

import unsafe as _

//go:linkname asm_func internal/runtime/startlinetest.AsmFunc
// Defined in func_amd64.s, this is a trivial assembly function that calls
// runtime_test.callerStartLine.
export extern function asm_func() -> integer

//go:linkname caller_start_line internal/runtime/startlinetest.CallerStartLine
// Provided by runtime_test.
export let mutable caller_start_line: (boolean) -> integer

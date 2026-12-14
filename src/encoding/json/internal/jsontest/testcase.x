// Copyright 2023 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.
//go:build goexperiment.jsonv2

// Translated from go1.27.5 src/encoding/json/internal/jsontest/testcase.go
module jsontest

import fmt
import path
import runtime

// CaseName is a case name annotated with a file and line.
export struct CaseName {
    export name: string,
    export where: CasePos,
}

// name annotates a case name with the file and line of the caller.
export function name(s: string) -> CaseName {
    let mutable c = CaseName {}
    c.name = s
    runtime::callers(2, c.where.pc[..])
    return c
}

// CasePos represents a file and line number.
export struct CasePos {
    pc: [uintptr; 1],
}

export function (pos: CasePos).string() -> string {
    let mutable frames = runtime::callers_frames(pos.pc[..])
    let (frame, _) = frames.next()
    return fmt::sprintf("%s:%d", path::base(frame.file), frame.line)
}

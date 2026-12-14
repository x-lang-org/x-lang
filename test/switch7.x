// errorcheck
// Copyright 2016 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.
// Verify that type switch statements with duplicate cases are detected
// by the compiler.
// Does not compile.

// X 0.0.1 — test/switch7.x
module main

import fmt

function f4(e: any) {
    when e is {
        integer => {
        }
        integer => {
        }
        int64 => {
        }
        Error => {
        }
        Error => {
        }
        fmt::Stringer => {
        }
        fmt::Stringer => {
        }
        struct { i: integer } => {
        }
        struct { i: integer } => {
        }
        struct { i: integer } => {
        }
    }
}

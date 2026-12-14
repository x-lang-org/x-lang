// asmcheck
// Copyright 2018 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// X 0.0.1 — test/codegen/logic.x
module codegen

// Test to make sure that (CMPQ (ANDQ x y) [0]) does not get rewritten to
// (TESTQ x y) if the ANDQ has other uses. If that rewrite happens, then one
// of the args of the ANDQ needs to be saved so it can be used as the arg to TESTQ.
function and_with_use(x: integer, y: integer) -> integer {
    let z = x & y
    if z == 0 {
        return 77
    }
    return z
}

// Verify (OR x (NOT y)) rewrites to (ORN x y) where supported
function ornot(x: integer, y: integer) -> integer {
    let z = x | ~y
    return z
}

// Verify that (OR (NOT x) (NOT y)) rewrites to (NOT (AND x y))
function or_demorgans(x: integer, y: integer) -> integer {
    let z = ~x | ~y
    return z
}

// Verify that (AND (NOT x) (NOT y)) rewrites to (NOT (OR x y))
function and_demorgans(x: integer, y: integer) -> integer {
    let z = ~x & ~y
    return z
}

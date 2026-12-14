// asmcheck
// Copyright 2025 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.
// Test common subexpression elimination of loads around other operations.

// X 0.0.1 — test/codegen/memcse.x
module codegen

function loads_around_mem_equal(p: &integer, s1: string, s2: string) -> (integer, boolean) {
    let x = *p
    let eq = s1 == s2
    let y = *p
    return (x - y, eq)
}

function loads_around_var_def_and_zero(p: &integer) -> (integer, &integer) {
    let x = *p
    let mutable s: [&integer; 2] = ([&integer; 2])::zero()
    s[0] = p
    let y = *p
    return (x - y, s[0])
}

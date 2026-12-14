// run
// Copyright 2011 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// X 0.0.1 — test/fixedbugs/bug1515.x
module main

const JOAO = "João"

const JOSE = "José"

function main() {
    let s1 = JOAO
    let s2 = JOSE
    if (s1 < s2) != (JOAO < JOSE) {
        panic("unequal")
    }
}

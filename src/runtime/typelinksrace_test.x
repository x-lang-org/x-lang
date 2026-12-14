// Copyright 2026 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// Translated from go1.27.5 src/runtime/typelinksrace_test.go
module runtime_test

import testing
import unsafe as _

//go:linkname test_typelinks_race runtime.TestTypelinksRace
export function test_typelinks_race(mutable t: &testing::T) {
    let output = run_test_prog(t, "testprog", "TypelinksRace")
    let want = "OK\n"
    if output != want {
        t.fatalf("want %s, got %s\n", want, output)
    }
}

// Copyright 2026 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// X 0.0.1 — src/runtime/typelinksrace_test.x
module runtime_test

import testing
import unsafe as _

//x:linkname test_typelinks_race runtime.TestTypelinksRace
export function test_typelinks_race(mutable t: &testing::T) {
    let output = run_test_prog(t, "testprog", "TypelinksRace")
    let want = "OK\n"
    if output != want {
        t.fatalf("want %s, got %s\n", want, output)
    }
}

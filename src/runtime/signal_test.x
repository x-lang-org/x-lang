// Copyright 2026 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// Translated from go1.27.5 src/runtime/signal_test.go
module runtime_test

import runtime
import testing

export function test_signal_bogus(mutable t: &testing::T) {
    if runtime::GOOS == "plan9" {
        t.common.skip("No syscall.Signal on plan9")
    }
    t.parallel()
    let output = run_test_prog(t, "testprog", "SignalBogus")
    let want = "OK\n"
    if output != want {
        t.common.fatalf("output is not %q\n%s", want, output)
    }
}

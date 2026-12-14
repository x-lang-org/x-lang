// Copyright 2026 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// X 0.0.1 — src/runtime/signal_test.x
module runtime_test

import runtime
import testing
import unsafe as _

//x:linkname test_signal_bogus runtime.TestSignalBogus
export function test_signal_bogus(mutable t: &testing::T) {
    if runtime::GOOS == "plan9" {
        t.skip("No syscall.Signal on plan9")
    }
    t.parallel()
    let output = run_test_prog(t, "testprog", "SignalBogus")
    let want = "OK\n"
    if output != want {
        t.fatalf("output is not %q\n%s", want, output)
    }
}

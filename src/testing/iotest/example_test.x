// Copyright 2020 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// Translated from go1.27.5 src/testing/iotest/example_test.go
module iotest_test

import errors
import fmt
import testing.iotest

export function example_err_reader() {
    let r = iotest::err_reader(errors::new("custom error"))
    let (n, err) = r.read(nil)
    fmt::printf("n:   %d\nerr: %q\n", n, err)
}

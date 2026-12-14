// Copyright 2019 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// X 0.0.1 — test/fixedbugs/issue30862.dir/main.x
module main

import fmt
import os
import "issue30862.dir/b"

function main() {
    let bad = b::test()
    if bad.length() > 0 {
        for (_, s) in bad {
            fmt::fprintf(os::stderr, "test failed: %s\n", s)
        }
        os::exit(1)
    }
}

// Copyright 2023 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// Translated from go1.27.5 src/cmd/go/internal/cfg/bench_test.go
module cfg

import cmd.internal.pathcache
import internal.testenv
import testing

export function benchmark_look_path(mutable b: &testing::B) {
    testenv::must_have_exec_path(b, "go")
    b.reset_timer()
    {
        let mutable i = 0
        while i < b.n {
            let (_, err) = pathcache::look_path("go")
            if err != nil {
                b.common.fatal(err)
            }
            i += 1
        }
    }
}

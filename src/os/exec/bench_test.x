// Copyright 2019 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// Translated from go1.27.5 src/os/exec/bench_test.go
module exec

import testing

export function benchmark_exec_hostname(mutable b: &testing::B) {
    b.report_allocs()
    let (path, err) = look_path("hostname")
    if err != nil {
        b.common.fatalf("could not find hostname: %v", err)
    }
    b.reset_timer()
    {
        let mutable i = 0
        while i < b.n {
            {
                let err = command(path).run()
                if err != nil {
                    b.common.fatalf("hostname: %v", err)
                }
            }
            i += 1
        }
    }
}

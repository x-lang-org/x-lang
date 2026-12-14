// Copyright 2025 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.
//x:build cgo

// X 0.0.1 — src/runtime/metrics_cgo_test.x
module runtime_test

import internal.race
import runtime
import testing
import unsafe as _

//x:linkname test_not_in_go_metric runtime.TestNotInGoMetric
export function test_not_in_go_metric(mutable t: &testing::T) {
    when runtime::GOOS is {
        "windows" | "plan9" => {
            t.skip("unsupported on Windows and Plan9")
        }
        "freebsd" => {
            if race::ENABLED {
                t.skipf("race + cgo freebsd not supported. See https://go.dev/issue/73788.")
            }
        }
    }
    let run = function(mutable t: &testing::T, name: string) {
        let output = run_test_prog(t, "testprogcgo", name)
        let want = "OK\n"
        if output != want {
            t.fatalf("output:\n%s\n\nwanted:\n%s", output, want)
        }
    }
    t.run("CgoCall", function(t: &testing::T) {
        run(t, "NotInGoMetricCgoCall")
    })
    t.run("CgoCallback", function(t: &testing::T) {
        run(t, "NotInGoMetricCgoCallback")
    })
    t.run("CgoCallAndCallback", function(t: &testing::T) {
        run(t, "NotInGoMetricCgoCallAndCallback")
    })
}

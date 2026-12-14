// Copyright 2018 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// Translated from go1.27.5 src/cmd/go/init_test.go
module main_test

import internal.testenv
import sync.atomic
import testing

// benchmark_exec_go_env measures how long it takes for 'go env GOARCH' to run.
// Since 'go' is executed, remember to run 'go install cmd/go' before running
// the benchmark if any changes were done.
export function benchmark_exec_go_env(mutable b: &testing::B) {
    testenv::must_have_exec(b)
    let (gotool, err) = testenv::go_tool()
    if err != nil {
        b.common.fatal(err)
    }
    let mutable n: int64 = 0
    let mutable user_time: int64 = 0
    let mutable system_time: int64 = 0
    b.reset_timer()
    b.run_parallel(function(mutable pb: &testing::PB) {
        while pb.next() {
            let mutable cmd = testenv::command(b, gotool, "env", "GOARCH")
            {
                let err = cmd.run()
                if err != nil {
                    b.common.fatal(err)
                }
            }
            atomic::add_int64(&n, 1)
            atomic::add_int64(&user_time, cmd.process_state.user_time() as int64)
            atomic::add_int64(&system_time, cmd.process_state.system_time() as int64)
        }
    })
    b.report_metric((user_time as float) / (n as float), "user-ns/op")
    b.report_metric((system_time as float) / (n as float), "sys-ns/op")
}

// Copyright 2012 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

module race_test

import internal.testenv
import os
import os.exec
import testing

export function test_no_race_cx_sync(mutable t: &testing::T) {
    let mutable cmd = exec::command(testenv::go_tool_path(t), "run", "-race", "cx_test_main.go")
    cmd.stdout = os::stdout
    cmd.stderr = os::stderr
    {
        let mutable err = cmd.run()
        if err != nil {
            t.fatalf("program exited with error: %v\n", err)
        }
    }
}

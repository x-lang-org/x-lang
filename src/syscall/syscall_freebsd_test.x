// Copyright 2018 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.
//x:build freebsd

// X 0.0.1 — src/syscall/syscall_freebsd_test.x
module syscall_test

import os
import testing
import unsafe as _

//x:linkname test_main syscall.TestMain
export function test_main(mutable m: &testing::M) {
    if os::getenv("GO_DEATHSIG_PARENT") == "1" {
        death_signal_parent()
    } else if os::getenv("GO_DEATHSIG_CHILD") == "1" {
        death_signal_child()
    }
    os::exit(m.run())
}

// Copyright 2018 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.
//go:build freebsd

// Translated from go1.27.5 src/syscall/syscall_freebsd_test.go
module syscall_test

import os
import testing
import unsafe as _

//go:linkname test_main syscall.TestMain
export function test_main(mutable m: &testing::M) {
    if os::getenv("GO_DEATHSIG_PARENT") == "1" {
        death_signal_parent()
    } else if os::getenv("GO_DEATHSIG_CHILD") == "1" {
        death_signal_child()
    }
    os::exit(m.run())
}

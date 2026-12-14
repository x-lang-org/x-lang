// Copyright 2019 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// Translated from go1.27.5 src/cmd/cgo/internal/test/test_windows.go
module cgotest

import internal.syscall.windows
import syscall
import testing

let mutable syscall_dot_sigchld: syscall::Signal = 0

// uses_ucrt reports whether the test is using the Windows UCRT (Universal C Runtime).
function uses_ucrt(mutable t: &testing::T) -> boolean {
    let (name, mutable err) = syscall::utf16_ptr_from_string("ucrtbase.dll")
    if err != nil {
        t.common.fatal(err)
    }
    let mutable h: syscall::Handle = 0
    (h, err) = windows::get_module_handle(name)
    return err == nil and h != 0
}

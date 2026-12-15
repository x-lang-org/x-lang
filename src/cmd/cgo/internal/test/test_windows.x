// Copyright 2019 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// X 0.0.2 — src/cmd/cgo/internal/test/test_windows.x
module cgotest

import internal.syscall.windows
import syscall
import testing

let mutable syscall_dot_sigchld: syscall::Signal

// uses_ucrt reports whether the test is using the Windows UCRT (Universal C Runtime).
function uses_ucrt(mutable t: &testing::T) -> boolean {
    let (name, mutable err) = syscall::utf16_ptr_from_string("ucrtbase.dll")
    if err != nil {
        t.fatal(err)
    }
    let (h, _re_0_1) = windows::get_module_handle(name)
    err = _re_0_1
    return err == nil and h != 0
}

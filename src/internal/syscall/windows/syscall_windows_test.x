// Copyright 2026 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// Translated from go1.27.5 src/internal/syscall/windows/syscall_windows_test.go
module windows_test

import internal.syscall.windows
import strings
import testing
import unicode.utf16
import unsafe as _

//go:linkname test_utf16_ptr_to_string_allocs internal/syscall/windows.TestUTF16PtrToStringAllocs
export function test_utf16_ptr_to_string_allocs(t: &testing::T) {
    let msg = "Hello, world 🐻"
    test_utf16_ptr_to_string_allocs_inner(t, msg)
    test_utf16_ptr_to_string_allocs_inner(t, strings::repeat(msg, 10))
}

//go:linkname test_utf16_ptr_to_string_allocs_inner internal/syscall/windows.testUTF16PtrToStringAllocs
function test_utf16_ptr_to_string_allocs_inner(mutable t: &testing::T, msg: string) {
    let mutable in = utf16::encode((msg + "\x00") as [character])
    let mutable out: string = ""
    let alloccnt = testing::allocs_per_run(1000, function() {
        out = windows::utf16_ptr_to_string(&in[0])
    })
    if out != msg {
        t.errorf("windows.UTF16PtrToString(%v) returned %q; want %q", in, out, msg)
    }
    if alloccnt > 1.01 {
        t.errorf("windows.UTF16PtrToString(%v) made %v allocs per call; want 1", in, alloccnt)
    }
}

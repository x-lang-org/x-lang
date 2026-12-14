// Copyright 2022 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.
//go:build unix

// Translated from go1.27.5 src/runtime/syscall_unix_test.go
module runtime_test

import runtime
import syscall
import testing
import unsafe as _

//go:linkname test_syscall_flag_alignment runtime.TestSyscallFlagAlignment
export function test_syscall_flag_alignment(mutable t: &testing::T) {
    let check = function(name: string, got: integer, want: integer) {
        if got != want {
            t.errorf("flag %s does not line up: got %d, want %d", name, got, want)
        }
    }
    check("O_WRONLY", runtime::o_wronly, syscall::O_WRONLY)
    check("O_CREAT", runtime::o_creat, syscall::O_CREAT)
    check("O_TRUNC", runtime::o_trunc, syscall::O_TRUNC)
}

// Copyright 2022 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.
//x:build unix

// X 0.0.2 — src/runtime/syscall_unix_test.x
module runtime_test

import runtime
import syscall
import testing

export function test_syscall_flag_alignment(mutable t: &testing::T) {
    let check = function(name: string, got: integer, want: integer) {
        if got != want {
            t.errorf("flag %s does not line up: got %d, want %d", name, got, want)
        }
    }
    check("O_WRONLY", runtime::O_WRONLY, syscall::O_WRONLY)
    check("O_CREAT", runtime::O_CREAT, syscall::O_CREAT)
    check("O_TRUNC", runtime::O_TRUNC, syscall::O_TRUNC)
}

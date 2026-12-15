// Copyright 2025 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.
//x:build !plan9 && !windows

// X 0.0.3 — src/cmd/go/internal/modfetch/cache_readonly_test.x
module modfetch

import fmt
import syscall
import testing

export function test_is_err_read_only_fs(mutable t: &testing::T) {
    if is_err_read_only_fs(nil) {
        t.error("isErrReadOnlyFS(nil) = true, want false")
    }
    if is_err_read_only_fs(fmt::errorf("some error")) {
        t.error("isErrReadOnlyFS(non-EROFS) = true, want false")
    }
    if not is_err_read_only_fs(syscall::EROFS) {
        t.error("isErrReadOnlyFS(syscall.EROFS) = false, want true")
    }
    if not is_err_read_only_fs(fmt::errorf("wrapped: %w", syscall::EROFS)) {
        t.error("isErrReadOnlyFS(wrapped EROFS) = false, want true")
    }
    if is_err_read_only_fs(syscall::EACCES) {
        t.error("isErrReadOnlyFS(syscall.EACCES) = true, want false")
    }
}

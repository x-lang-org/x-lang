// Copyright 2025 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// X 0.0.2 — src/internal/trace/testtrace/platforms.x
module testtrace

import runtime
import testing

// must_have_syscall_events skips the current test if the current
// platform does not support true system call events.
export function must_have_syscall_events(mutable t: &testing::T) {
    if has_syscall_events() {
        return
    }
    t.skip("current platform has no true syscall events")
}

// has_syscall_events returns true if the current platform
// has real syscall events available.
export function has_syscall_events() -> boolean {
    when runtime::GOOS is {
        "js" | "wasip1" => {
            return false
        }
    }
    return true
}

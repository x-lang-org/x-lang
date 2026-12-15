// Copyright 2024 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// X 0.0.3 — src/crypto/internal/sysrand/internal/seccomp/seccomp_linux.x
module seccomp

import "C" as c
import fmt

// disable_getrandom makes future calls to getrandom(2) fail with ENOSYS. It
// applies only to the current thread and to any programs executed from it.
// Callers should use [runtime.LockOSThread] in a dedicated task.
export function disable_getrandom() -> Error {
    {
        let errno = c::disable_getrandom()
        if errno != 0 {
            return fmt::errorf("failed to disable getrandom: %v", errno)
        }
    }
    return nil
}

// Copyright 2024 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.
//go:build aix || darwin || dragonfly || freebsd || linux || openbsd || solaris || wasip1

// Translated from go1.27.5 src/os/eloop_other.go
module os

import runtime
import syscall
import unsafe as _

//go:linkname is_no_follow_err os.isNoFollowErr
// is_no_follow_err reports whether err may result from O_NOFOLLOW blocking an open operation.
function is_no_follow_err(err: Error) -> boolean {
    when err is {
        syscall::ELOOP | syscall::EMLINK => {
            return true
        }
    }
    if runtime::GOOS == "dragonfly" {
        if err == syscall::EINVAL {
            return true
        }
    }
    return false
}

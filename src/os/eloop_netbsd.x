// Copyright 2024 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.
//x:build netbsd

// X 0.0.2 — src/os/eloop_netbsd.x
module os

import syscall
import unsafe as _

//x:linkname is_no_follow_err os.isNoFollowErr
// is_no_follow_err reports whether err may result from O_NOFOLLOW blocking an open operation.
function is_no_follow_err(err: Error) -> boolean {
    when err is {
        syscall::ELOOP | syscall::EMLINK | syscall::EFTYPE => {
            return true
        }
    }
    return false
}

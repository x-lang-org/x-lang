// Copyright 2023 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.
//x:build unix

// X 0.0.2 — src/runtime/os_unix.x
module runtime

import unsafe as _

// These values are the same on all known Unix systems.
// If we find a discrepancy some day, we can split them out.
const F_SETFD = 2

const FD_CLOEXEC = 1

//x:linkname closeonexec_inner runtime.closeonexec
//x:nosplit
function closeonexec_inner(fd: int32) {
    fcntl_inner(fd, F_SETFD, FD_CLOEXEC)
}

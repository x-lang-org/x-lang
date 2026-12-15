// Copyright 2015 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.
//x:build gccgo && linux && amd64

// X 0.0.1 — src/cmd/vendor/golang.org/x/sys/unix/gccgo_linux_amd64.x
module unix

import syscall
import unsafe as _

//x:linkname real_gettimeofday cmd/vendor/golang.org/x/sys/unix.realGettimeofday
// extern gettimeofday
extern function real_gettimeofday(_: &Timeval, _: &byte) -> int32

function gettimeofday(tv: &Timeval) -> syscall::Errno {
    let r = real_gettimeofday(tv, nil)
    if r < 0 {
        return syscall::get_errno()
    }
    return 0
}

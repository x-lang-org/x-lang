// Copyright 2023 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.
//x:build freebsd || (netbsd && go1.25)

// X 0.0.1 — src/cmd/link/internal/ld/outbuf_bsd.x
module ld

import internal.syscall.unix
import syscall

function (mutable out: &OutBuf).fallocate(size: uint64) -> Error {
    let err = unix::posix_fallocate(out.f.fd() as integer, 0, size as int64)
    if err == syscall::EINVAL {
        return err_no_fallocate
    }
    return err
}

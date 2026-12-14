// Copyright 2020 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// Translated from go1.27.5 src/cmd/link/internal/ld/outbuf_linux.go
module ld

import syscall

function (mutable out: &OutBuf).fallocate(size: uint64) -> Error {
    return syscall::fallocate(out.f.fd() as integer, 0, 0, size as int64)
}

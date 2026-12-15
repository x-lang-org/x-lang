// Copyright 2020 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.
//x:build !darwin && !freebsd && !linux && !(netbsd && go1.25)

// X 0.0.2 — src/cmd/link/internal/ld/outbuf_nofallocate.x
module ld

function (out: &OutBuf).fallocate(size: uint64) -> Error {
    return err_no_fallocate
}

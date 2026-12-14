// Copyright 2020 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.
//go:build !darwin && !freebsd && !linux && !(netbsd && go1.25)

// Translated from go1.27.5 src/cmd/link/internal/ld/outbuf_nofallocate.go
module ld

function (out: &OutBuf).fallocate(size: uint64) -> Error {
    return err_no_fallocate
}

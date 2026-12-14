// Copyright 2022 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// Translated from go1.27.5 src/runtime/covermeta.go
module runtime

import internal.coverage.rtcov
import unsafe

//go:linkname add_cov_meta runtime.addCovMeta
// The compiler emits calls to runtime.addCovMeta
// but this code has moved to rtcov.AddMeta.
function add_cov_meta(p: unsafe::Pointer, dlen: uint32, hash: [byte; 16], pkgpath: string, pkgid: integer, cmode: uint8, cgran: uint8) -> uint32 {
    let id = rtcov::add_meta(p, dlen, hash, pkgpath, pkgid, cmode, cgran)
    if id == 0 {
        throw("runtime.addCovMeta: coverage package map collision")
    }
    return id
}

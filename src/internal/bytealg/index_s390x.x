// Copyright 2018 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// Translated from go1.27.5 src/internal/bytealg/index_s390x.go
module bytealg

import internal.cpu
import unsafe as _

export const MAX_BRUTE_FORCE = 64

function init() {
    if cpu::s390_x.has_vx {
        max_len = 64
    }
}

//go:linkname cutover internal/bytealg.Cutover
// cutover reports the number of failures of IndexByte we should tolerate
// before switching over to Index.
// n is the number of bytes processed so far.
// See the bytes.Index implementation for details.
export function cutover(n: integer) -> integer {
    return (n + 16) / 8
}

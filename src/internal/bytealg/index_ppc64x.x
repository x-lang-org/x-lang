// Copyright 2021 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.
//go:build ppc64 || ppc64le

// Translated from go1.27.5 src/internal/bytealg/index_ppc64x.go
module bytealg

import internal.cpu
import unsafe as _

export const MAX_BRUTE_FORCE = 16

//go:linkname supports_power9 internal/bytealg.SupportsPower9
export let supports_power9 = cpu::ppc64.is_power9

function init() {
    max_len = 32
}

//go:linkname cutover internal/bytealg.Cutover
// cutover reports the number of failures of IndexByte we should tolerate
// before switching over to Index.
// n is the number of bytes processed so far.
// See the bytes.Index implementation for details.
export function cutover(n: integer) -> integer {
    return (n + 16) / 8
}

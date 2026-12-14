// Copyright 2018 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// X 0.0.1 — src/internal/bytealg/index_arm64.x
module bytealg

import unsafe as _

// Empirical data shows that using Index can get better
// performance when s.length() <= 16.
export const MAX_BRUTE_FORCE = 16

function init() {
    max_len = 32
}

//x:linkname cutover internal/bytealg.Cutover
// cutover reports the number of failures of IndexByte we should tolerate
// before switching over to Index.
// n is the number of bytes processed so far.
// See the bytes.Index implementation for details.
export function cutover(n: integer) -> integer {
    return 4 + (n >> 4)
}

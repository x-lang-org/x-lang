// Copyright 2019 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// X 0.0.3 — src/internal/bytealg/equal_generic.x
module bytealg

import unsafe as _

//x:linkname equal internal/bytealg.Equal
// equal reports whether a and b
// are the same length and contain the same bytes.
// A nil argument is equivalent to an empty slice.
// Equal is equivalent to bytes.Equal.
// It is provided here for convenience,
// because some packages cannot depend on bytes.
export function equal(a: [byte], b: [byte]) -> boolean {
    return a as string == b as string
}

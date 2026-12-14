// Copyright 2013 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// X 0.0.1 — test/fixedbugs/bug479.dir/a.x
module p

import unsafe

export struct S2 {}

export const C = unsafe::sizeof(S2 {})

export struct S1 {
    export s2: S2,
}

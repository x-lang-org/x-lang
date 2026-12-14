// errorcheck
// Copyright 2021 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// X 0.0.1 — test/fixedbugs/issue49005b.x
module p

import unsafe as _

export interface T {
    function m()
}

//x:linkname f main.F
export extern function f() -> T

export struct X {}

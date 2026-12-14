// errorcheck -complete
// Copyright 2021 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// X 0.0.1 — test/fixedbugs/issue48097.x
module p

import unsafe as _

//x:linkname f main.F
export extern function f()

//x:linkname f_inner main.f
//x:noescape
function f_inner() {
}

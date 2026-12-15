// Copyright 2024 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

module p

import unsafe as _

// f1 is pushed from main.
//
//x:linkname f1
extern function f1()

// Push f2 to main.
//
//x:linkname f2 main.f2
function f2() {
}

export function f() {
    f1()
}

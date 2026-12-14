// compile
// Copyright 2022 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// X 0.0.1 — test/fixedbugs/issue52701.x
module p

export struct T1 {}

export struct T2 {}

function f() {
    when T1 {} is {
        T2 {} as T1 => {
        }
    }
}

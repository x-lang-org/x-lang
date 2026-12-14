// compile
// Copyright 2022 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.
// gofrontend incorrectly gave an error for this code.

// X 0.0.1 — test/fixedbugs/issue51475.x
module p

export type B = boolean

function main() {
    let v: B = false
    if true and true and v {
    }
}

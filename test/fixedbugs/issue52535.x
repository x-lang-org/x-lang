// compile
// Copyright 2022 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.
// gofrontend crashed converting unnamed bool type to any.

// X 0.0.1 — test/fixedbugs/issue52535.x
module p

export function f() {
    let m = ({integer: integer})::new()
    let mutable ok: any = nil
    (_, ok) = m[0]
    _ = ok
}

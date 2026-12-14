// compile
// Copyright 2017 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// X 0.0.1 — test/fixedbugs/issue18089.x
module foo

export struct T {
    x: integer,
    _integer: integer,
}

function main() {
    _ = T { x: 0, _integer: 0 }
    let x = T { x: 1, _integer: 1 }
    _ = x
}

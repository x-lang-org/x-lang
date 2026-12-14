// compile
// Copyright 2026 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.
// Issue 77303: compiler crash on array of zero-size ASPECIAL elements.

// X 0.0.1 — test/fixedbugs/issue77303.x
module p

struct ZeroSizeSpecial {
    _pad0: [float; 0],
}

let mutable x: [ZeroSizeSpecial; 3]

function f() -> boolean {
    return x == x
}

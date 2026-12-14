// errorcheck
// Copyright 2018 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.
// Non-Go-constant but constant values aren't ok for array sizes.

// X 0.0.1 — test/fixedbugs/issue28079b.x
module p

import unsafe

export type T = [integer; nil as unsafe::Pointer as uintptr]

function f() {
    _ = complex(1 << (nil as unsafe::Pointer as uintptr), 0)
}

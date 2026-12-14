// compile
// Copyright 2011 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// X 0.0.1 — test/fixedbugs/bug319.x
module main

import unsafe

function main() {
    let mutable x: integer = 0
    let a = (&x) as unsafe::Pointer as uintptr as uint64
    let b = (&x) as unsafe::Pointer as uintptr as uint32
    let c = (&x) as unsafe::Pointer as uintptr as uint16
    let d = (&x) as unsafe::Pointer as uintptr as int64
    let e = (&x) as unsafe::Pointer as uintptr as int32
    let f = (&x) as unsafe::Pointer as uintptr as int16
    (_, _, _, _, _, _) = (a, b, c, d, e, f)
}

// errorcheck
// Copyright 2011 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.
// Issue 2627 -- unsafe.Pointer type isn't handled nicely in some errors

// X 0.0.1 — test/fixedbugs/bug390.x
module main

import unsafe

function main() {
    let x: &integer = nil
    _ = (x as unsafe::Pointer) - (x as unsafe::Pointer)
}

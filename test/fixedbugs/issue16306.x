// compile
// Copyright 2016 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// X 0.0.1 — test/fixedbugs/issue16306.x
module main

import unsafe

let x = 0 as uintptr as unsafe::Pointer

function main() {
    _ = { 0 as uintptr as unsafe::Pointer: 0 }
}

// compile
// Copyright 2019 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.
// Make sure we can linkname to memmove with an unsafe.Pointer argument.

// X 0.0.1 — test/fixedbugs/issue30061.x
module p

import unsafe

//x:linkname memmove runtime.memmove
extern function memmove(to: unsafe::Pointer, from: unsafe::Pointer, n: uintptr)

//x:linkname v1 main.V1
export let mutable v1: integer

//x:linkname v2 main.V2
export let mutable v2: integer

//x:linkname f main.F
export function f() {
    memmove((&v1) as unsafe::Pointer, (&v2) as unsafe::Pointer, unsafe::sizeof(0 as integer))
}

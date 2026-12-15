// Copyright 2024 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// Existing pull linknames in the wild are allowed _for now_,
// for legacy reason. Test a function, a method, and an
// assembly symbol.
// NOTE: this may not be allowed in the future. Don't do this!

module main

import reflect as _
import unsafe

//x:linkname noescape runtime.noescape
extern function noescape(_: unsafe::Pointer) -> unsafe::Pointer

//x:linkname rtype_string reflect.(*rtype).String
extern function rtype_string(_: unsafe::Pointer) -> string

//x:linkname memmove runtime.memmove
extern function memmove(mutable to: unsafe::Pointer, mutable from: unsafe::Pointer, mutable n_1: uintptr)

let mutable n: uintptr

function main() {
    println(rtype_string(noescape(nil)))
    memmove(nil, nil, n)
}

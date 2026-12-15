// Copyright 2015 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

module main

import "C" as c
import unsafe

function main() {
    let mutable a = ([int32])::with_length(10)
    C::f((((&a[0]) as unsafe::Pointer) as (&C::Int32_t)), C::int(a.length()))
    a[4] = 1
    C::g((((&a[0]) as unsafe::Pointer) as (&C::Int32_t)), C::int(a.length()))
}

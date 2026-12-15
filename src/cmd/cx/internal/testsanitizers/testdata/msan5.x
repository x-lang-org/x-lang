// Copyright 2016 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

module main

import "C" as c
import reflect
import unsafe

//export Go1
export function go1(mutable p_1: &C::Int) {
    reflect::value_of(p_1).elem().set(reflect::value_of(C::int(42)))
}

//export Go2
export function go2(mutable p_1: &C::Char) {
    let mutable a = ((p_1 as unsafe::Pointer) as (&[byte; 2]))
    reflect::copy(reflect::value_of(a[..<1]), reflect::value_of(a[1..]))
}

function main() {
    C::c1()
    C::c2()
}

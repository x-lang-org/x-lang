// Copyright 2020 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

module main

import "C" as c

//export F
export function f(mutable t: C::T) {
    println(t.b, t.x, t.y)
}

function main() {
    C::cf(C::int(0))
}

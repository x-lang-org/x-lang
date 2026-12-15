// Copyright 2019 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// cx shouldn't crash if there is an extra argument with a C reference.

module main

import "C" as c
import unsafe

export function f() {
    let mutable i: integer = 0
    C::f(((&i) as unsafe::Pointer), C::int(0))
}

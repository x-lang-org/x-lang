// compile
// Copyright 2012 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.
// Issue 4200: 6g crashes when a type is larger than 4GB.

// X 0.0.1 — test/fixedbugs/bug458.x
module main

import unsafe

// N=16 on 32-bit arches, 256 on 64-bit arches.
// On 32-bit arches we don't want to test types
// that are over 4GB large.
export const N = 1 << unsafe::sizeof(0 as uintptr)

export type T = [[[[[[byte; 3]; 10]; 10]; 10]; 10]; N]

export function f(t: &T) -> byte {
    return t[0][0][0][0][0][0]
}

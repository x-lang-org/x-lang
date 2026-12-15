// Copyright 2020 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// Test that a live type's method is not live even if
// it matches an interface method, as long as the interface
// method is not used.

module main

export type T = integer

//x:noinline
export function (mutable self_recv: T).m_3() {
}

export interface I {
    function m()
}

let mutable p: &T

let mutable pp: &I

function main() {
    p = new(T)
    pp = new(I)
    *pp = *p
}

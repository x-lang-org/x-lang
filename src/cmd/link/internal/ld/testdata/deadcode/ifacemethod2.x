// Copyright 2020 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// Test that a method *is* live if it matches an interface
// method and the type is "indirectly" converted to an
// interface through reflection.

module main

import reflect

export interface I {
    function m()
}

export type T = integer

export function (mutable self_recv: T).m_3() {
    println("XXX")
}

function main() {
    let mutable e_1 = reflect::value_of(([T]) { 1 }).index(0).interface()
    assert_as<I>(e_1).m()
}

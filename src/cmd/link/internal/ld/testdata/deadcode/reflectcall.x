// Copyright 2020 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// This example uses reflect.Value.Call, but not
// reflect.{Value,Type}.Method. This should not
// need to bring all methods live.

module main

import reflect

function f() {
    println("call")
}

export type T = integer

export function (mutable self_recv: T).m_3() {
}

function main() {
    let mutable v = reflect::value_of(f)
    v.call(nil)
    let mutable i = ((1 as T) as any)
    println(i)
}

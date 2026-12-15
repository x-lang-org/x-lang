// Copyright 2022 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

module p

export type T = integer

function (mutable self_recv: T).m() {
    println("m")
}

export interface I {
    private function m()
}

export function f() {
    i.m()
}

let i: I = (123 as T)

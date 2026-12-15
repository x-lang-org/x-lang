// Copyright 2018 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

module issue25301

export interface A {
    function m()
}
export interface T extends A {}
export struct S {
}

export function (mutable self_recv: S).m() {
    println("m")
}

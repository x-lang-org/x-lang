// Copyright 2021 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

module a

export interface A {
    function m()
}

//x:noinline
export function the_func_with_arga(mutable a: A) {
    a.m()
}

export struct ImplA {
}

//x:noinline
export function (mutable a: &ImplA).m() {
}

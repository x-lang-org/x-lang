// compile
// Copyright 2021 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// X 0.0.1 — test/typeparam/issue48056.x
module p

export interface B<T> {
    function work()
}

export struct BImpl<T> {}

export function (b: &BImpl<T>).work() {
}

export struct A<T> {
    export b: B<T>,
}

export function (self_recv: A<T>).work() {
    self_recv.b.work()
}

function f<T>() {
    let s = &A<T> { b: &BImpl<T> {} }
    s.b.work()
}

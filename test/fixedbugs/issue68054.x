// compile
// Copyright 2024 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// X 0.0.1 — test/fixedbugs/issue68054.x
module p

export alias Seq<V> = ((V) -> boolean) -> unit

function f<E>(seq: Seq<E>) {
    return
}

function g() {
    f(nil as Seq<integer>)
}

export struct T<P> {}

export alias A<P> = T<P>

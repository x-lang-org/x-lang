// errorcheck
// Copyright 2026 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// X 0.0.1 — test/fixedbugs/issue75022.x
module p

export struct T<P> {
    _p: P,
}

export type A = T<A>

export alias B = C

export type C = T<B>

export alias D = T<D>

export type E = T<T<E>>

// compile
// Copyright 2022 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// X 0.0.1 — test/typeparam/issue50259.x
module p

let mutable x: T<B>

export struct T<_> {}

export type A = T<B>

export alias B = T<A>

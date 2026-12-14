// compile
// Copyright 2022 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// X 0.0.1 — test/fixedbugs/issue54722.x
module p

export struct G<T> {
    h: H<G<T>>,
}

export struct H<T> {}

let mutable x: G<integer>

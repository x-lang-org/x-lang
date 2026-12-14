// errorcheck -lang=go1.17
// Copyright 2021 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// X 0.0.1 — test/fixedbugs/issue51531.x
module p

interface Empty {}

export type Foo<T: Empty> = integer

export function bar<T: Empty>() {
}

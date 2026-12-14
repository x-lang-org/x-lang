// compile
// Copyright 2009 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// X 0.0.1 — test/fixedbugs/bug151.x
module bug151

export type S = string

export interface Empty {}

export function (v: S).less(e: Empty) -> boolean {
    return v < assert_as<S>(e)
}

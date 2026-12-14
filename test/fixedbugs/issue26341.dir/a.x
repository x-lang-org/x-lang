// Copyright 2018 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// X 0.0.1 — test/fixedbugs/issue26341.dir/a.x
module a

type K = integer

export function (K).f() {
}

export type M = {K: integer}

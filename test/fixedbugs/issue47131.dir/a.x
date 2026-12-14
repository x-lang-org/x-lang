// Copyright 2021 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// X 0.0.1 — test/fixedbugs/issue47131.dir/a.x
module a

export type MyInt = integer

export alias MyIntAlias = MyInt

export function (mia: &MyIntAlias).get() -> integer {
    return (*mia) as integer
}

// Copyright 2021 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// X 0.0.1 — test/fixedbugs/issue43551.dir/b.x
module b

import "./a"

export type S = a::S

export type Key = a::Key

export function (s: S).a() -> Key {
    return a::s(s).a() as Key
}

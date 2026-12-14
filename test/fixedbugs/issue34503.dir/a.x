// Copyright 2019 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// X 0.0.1 — test/fixedbugs/issue34503.dir/a.x
module a

import unsafe

export type HookFunc = (uint64) -> unit

export let mutable hook_v: unsafe::Pointer

export function hook(x: uint64) {
    (*(hook_v as &HookFunc))(x)
}

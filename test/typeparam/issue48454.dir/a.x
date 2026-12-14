// Copyright 2021 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// X 0.0.1 — test/typeparam/issue48454.dir/a.x
module a

import sync

export struct Val<T> {
    mu: sync::RWMutex,
    val: T,
}

export function (mutable v: &Val<T>).has() {
    v.mu.r_lock()
}

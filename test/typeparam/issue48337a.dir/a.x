// Copyright 2021 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// X 0.0.1 — test/typeparam/issue48337a.dir/a.x
module a

import fmt
import sync

export interface WrapperWithLock<T> {
    function print_with_lock()
}

export function new_wrapper_with_lock<T>(value: T) -> WrapperWithLock<T> {
    return &WrapperWithLock_inner<T> { object: value }
}

struct WrapperWithLock_inner<T> {
    export lock: sync::Mutex,
    export object: T,
}

export function (mutable w: &WrapperWithLock_inner<T>).print_with_lock() {
    w.lock.lock()
    defer w.lock.unlock()
    fmt::println(w.object)
}

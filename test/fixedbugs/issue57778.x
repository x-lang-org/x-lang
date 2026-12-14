// compile
// Copyright 2023 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// X 0.0.1 — test/fixedbugs/issue57778.x
module p

export struct FreeListG<T> {
    freelist: [&Node<T>],
}

struct Node<T> {}

export function new_free_list_g<T>(size: integer) -> &FreeListG<T> {
    return &FreeListG<T> { freelist: ([&Node<T>])::with_capacity(size) }
}

let bf = new_free_list_g<&integer>(1024)

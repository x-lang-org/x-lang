// compile -d=checkptr
// Copyright 2022 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// X 0.0.1 — test/typeparam/issue50993.x
module main

import sync.atomic
import unsafe

export struct Node<T> {
    export next: &Node<T>,
}

export function load_pointer<T>(addr: &&T) -> &T {
    return atomic::load_pointer(addr as unsafe::Pointer as &unsafe::Pointer) as &T
}

export function (q: &Node<T>).pop() {
    let mutable tail: &Node<T> = nil
    let head: &Node<T> = nil
    if head == load_pointer(&tail) {
    }
}

function main() {
    let mutable ch = Node<uint64> {}
    ch.pop()
}

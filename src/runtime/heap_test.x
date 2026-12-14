// Copyright 2023 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// Translated from go1.27.5 src/runtime/heap_test.go
module runtime_test

import testing
import unsafe as _

//go:linkname heap_objects_can_move runtime.heapObjectsCanMove
extern function heap_objects_can_move() -> boolean

//go:linkname test_heap_objects_can_move runtime.TestHeapObjectsCanMove
export function test_heap_objects_can_move(mutable t: &testing::T) {
    if heap_objects_can_move() {
        t.fatalf("heap objects can move!")
    }
}

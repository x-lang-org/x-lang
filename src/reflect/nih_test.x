// Copyright 2009 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.
//go:build cgo

// Translated from go1.27.5 src/reflect/nih_test.go
module reflect_test

import reflect as .
import runtime.cgo
import testing
import unsafe

struct Nih {
    _incomplete: cgo::Incomplete,
    x: integer,
}

let global_nih = Nih { x: 7 }

//go:linkname test_not_in_heap_deref reflect.TestNotInHeapDeref
export function test_not_in_heap_deref(mutable t: &testing::T) {
    let mutable v = value_of(nil as &Nih)
    v.elem()
    should_panic("reflect: call of reflect.Value.Field on zero Value", function() {
        v.elem().field(0)
    })
    v = value_of(&global_nih)
    {
        let got = v.elem().field(1).int()
        if got != 7 {
            t.fatalf("got %d, want 7", got)
        }
    }
    v = value_of((&integer::zero()) as unsafe::Pointer as &Nih)
    should_panic("reflect: reflect.Value.Elem on an invalid notinheap pointer", function() {
        v.elem()
    })
    should_panic("reflect: reflect.Value.Pointer on an invalid notinheap pointer", function() {
        v.pointer()
    })
    should_panic("reflect: reflect.Value.UnsafePointer on an invalid notinheap pointer", function() {
        v.unsafe_pointer()
    })
}

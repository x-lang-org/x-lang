// Copyright 2025 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// Translated from go1.27.5 src/internal/runtime/gc/scan/expand_reference.go
module scan

import internal.goarch
import internal.runtime.gc
import unsafe as _

//go:linkname expand_reference internal/runtime/gc/scan.ExpandReference
// expand_reference is a reference implementation of an expander function
// that translates object mark bits into a bitmap of one bit per word of
// marked object, assuming the object is of the provided size class.
export function expand_reference(size_class: integer, packed: &gc::ObjMask, mutable unpacked: &gc::PtrMask) {
    let size = gc::size_class_to_size[size_class] as uintptr
    let n_obj = (gc::size_class_to_n_pages[size_class] as uintptr) * gc::PAGE_SIZE / size
    let f = size / goarch::PTR_SIZE
    {
        let mutable i: uintptr = 0
        while i < n_obj {
            if packed[i / goarch::PTR_BITS] & ((1 as uintptr) << (i % goarch::PTR_BITS)) == 0 {
                i += 1
                continue
            }
            {
                let mutable j: uintptr = 0
                while j < f {
                    let b = i * f + j
                    unpacked[b / goarch::PTR_BITS] |= (1 as uintptr) << (b % goarch::PTR_BITS)
                    j += 1
                }
            }
            i += 1
        }
    }
}

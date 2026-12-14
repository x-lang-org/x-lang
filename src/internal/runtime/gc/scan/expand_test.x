// Copyright 2025 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// Translated from go1.27.5 src/internal/runtime/gc/scan/expand_test.go
module scan_test

import internal.goarch
import internal.runtime.gc
import internal.runtime.gc.scan
import testing
import unsafe as _

type ExpandFunc = (integer, &gc::ObjMask, &gc::PtrMask) -> unit

//go:linkname test_expand internal/runtime/gc/scan.testExpand
function test_expand(t: &testing::T, exp_f: ExpandFunc) {
    let exp_r = scan::expand_reference
    test_objs(t, function(mutable t: &testing::T, size_class: integer, objs: &gc::ObjMask) {
        let mutable want: gc::PtrMask = gc::PtrMask::zero()
        let mutable got: gc::PtrMask = gc::PtrMask::zero()
        exp_r(size_class, objs, &want)
        exp_f(size_class, objs, &got)
        for i in 0..<want.length() {
            if got[i] != want[i] {
                t.errorf("expansion differs from reference at bit %d", i * goarch::PTR_SIZE)
                if goarch::PTR_SIZE == 4 {
                    t.logf("got:  %032b", got[i])
                    t.logf("want: %032b", want[i])
                } else {
                    t.logf("got:  %064b", got[i])
                    t.logf("want: %064b", want[i])
                }
            }
        }
    })
}

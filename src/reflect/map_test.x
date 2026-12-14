// Copyright 2024 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// Translated from go1.27.5 src/reflect/map_test.go
module reflect_test

import reflect
import testing
import unsafe as _

//go:linkname test_group_size_zero reflect.TestGroupSizeZero
// See also runtime_test.TestGroupSizeZero.
export function test_group_size_zero(mutable t: &testing::T) {
    let st = reflect::type_for<struct {}>()
    let grp = reflect::map_group_of(st, st)
    if grp.size() <= 8 {
        t.errorf("Group size got %d want >8", grp.size())
    }
}

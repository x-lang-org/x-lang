// Copyright 2018 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.
//x:build darwin

// X 0.0.1 — src/cmd/cgo/internal/test/issue24161res/restype.x
module issue24161res

import "C" as c
import reflect
import testing

export function test(mutable t: &testing::T) {
    {
        let k = reflect::type_of(c::cf_array_create(0, nil, 0, nil)).kind()
        if k != reflect::UINTPTR {
            t.fatalf("bad kind %s\n", k)
        }
    }
}

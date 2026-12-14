// Copyright 2017 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// Translated from go1.27.5 src/cmd/internal/edit/edit_test.go
module edit

import testing

export function test_edit(mutable t: &testing::T) {
    let mutable b = new_buffer("0123456789" as [byte])
    b.insert(8, ",7½,")
    b.replace(9, 10, "the-end")
    b.insert(10, "!")
    b.insert(4, "3.14,")
    b.insert(4, "π,")
    b.insert(4, "3.15,")
    b.replace(3, 4, "three,")
    let want = "012three,3.14,π,3.15,4567,7½,8the-end!"
    let s = b.string()
    if s != want {
        t.common.errorf("b.String() = %q, want %q", s, want)
    }
    let sb = b.bytes()
    if sb as string != want {
        t.common.errorf("b.Bytes() = %q, want %q", sb, want)
    }
}

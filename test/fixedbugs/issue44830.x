// run
// Copyright 2021 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// X 0.0.1 — test/fixedbugs/issue44830.x
module main

import reflect
import unsafe

function main() {
    let t = reflect::type_of(nil as unsafe::Pointer)
    {
        let pkg_path = t.pkg_path()
        if pkg_path != "unsafe" {
            panic("unexpected t.PkgPath(): " + pkg_path)
        }
    }
}

// compile
// Copyright 2016 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// X 0.0.1 — test/fixedbugs/issue15604.x
module bug

import os

function f(mutable err: Error) {
    let mutable ok: boolean = false
    {
        (err, ok) = try_as<&os::PathError>(err)
        if ok {
            if err == os::err_not_exist {
            }
        }
    }
}

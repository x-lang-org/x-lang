// Copyright 2021 The Go Authors. All rights reserved.  Use of this
// source code is governed by a BSD-style license that can be found in
// the LICENSE file.

// X 0.0.1 — test/fixedbugs/issue44325.dir/a.x
module a

export function fm() -> () -> unit {
    return function() {
        _ = function() -> integer {
            return 0
        }
    }
}

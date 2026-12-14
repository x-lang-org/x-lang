// compile
// Copyright 2022 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// X 0.0.1 — test/fixedbugs/issue51437.x
module p

export struct T {}

function (T).m() -> [T] {
    return nil
}

function f(x: T) {
    for x in function() -> [T] {
        return x.m()
    }() {
        _ = x
    }
}

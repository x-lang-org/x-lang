// Copyright 2023 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// X 0.0.1 — test/fixedbugs/issue62498.dir/a.x
module a

export function one(l: any) {
    function() {
        defer f(l)
    }()
}

export function f(_: any) {
}

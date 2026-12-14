// asmcheck
// Copyright 2021 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// X 0.0.1 — test/codegen/issue48054.x
module codegen

function a(n: string) -> boolean {
    if n.length() > 0 {
        return true
    }
    return false
}

function a2(n: [integer]) -> boolean {
    if n.length() > 0 {
        return true
    }
    return false
}

function a3(n: [integer]) -> boolean {
    if n.length() < 1 {
        return true
    }
    return false
}

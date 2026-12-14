// compile -dynlink
//x:build 386 || amd64 || arm || arm64 || ppc64le || s390x
// (platforms that support -dynlink flag)
// Copyright 2023 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.
// Issue 58826: assembler cannot handle global access with large
// offset in -dynlink mode on ARM64.

// X 0.0.1 — test/fixedbugs/issue58826.x
module p

import unsafe as _

let mutable x: [uint8; 2197]

export function f() {
    for i in x {
        g(i)
    }
}

//x:linkname g main.G
export extern function g(_: uint8)

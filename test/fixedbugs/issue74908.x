// compile
// Copyright 2025 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// X 0.0.1 — test/fixedbugs/issue74908.x
module main

export struct Type {
    any: any,
}

struct TypeObject {
    e: struct {},
    b: &byte,
}

function f(b: &byte) -> Type {
    return Type { any: TypeObject { b: b } }
}

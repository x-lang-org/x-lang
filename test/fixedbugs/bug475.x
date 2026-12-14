// compile
// Copyright 2013 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.
// Variable in enclosing function with same name as field in struct
// composite literal confused gccgo.

// X 0.0.1 — test/fixedbugs/bug475.x
module p

struct S1 {
    f: &S1,
}

export function f() {
    let f: &S1 = nil
    _ = function() {
        _ = S1 { f: nil }
    }
    _ = f
}

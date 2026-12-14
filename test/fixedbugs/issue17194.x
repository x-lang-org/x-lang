// compile
// Copyright 2016 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// X 0.0.1 — test/fixedbugs/issue17194.x
module foo

function f(x: [any]) -> Error {
    let err: Error = nil
    for d in x {
        let (_, ok) = try_as<&integer>(d)
        if ok {
            return err
        }
    }
    return err
}

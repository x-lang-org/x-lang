// errorcheck -d=panic
// Copyright 2016 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.
// Issue 17588: internal compiler error in typecheckclosure()
// because in case of Func.Nname.Type == nil, Decldepth
// is not initialized in typecheckfunc(). This test
// produces that case.

// X 0.0.1 — test/fixedbugs/issue17588.x
module p

export type F = (T) -> unit

export function t(fn: F) {
    function() {
        fn(nil)
    }()
}

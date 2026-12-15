// Copyright 2019 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

module p

export function a(mutable x: interface { function x() -> integer }) -> integer {
    return x.x()
}

export function b(mutable x: interface { function x() -> integer }) -> integer {
    return x.x()
}

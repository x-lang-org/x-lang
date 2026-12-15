// Copyright 2014 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

module unsafeptr

import unsafe

function _() {
    let mutable x: unsafe::Pointer = nil
    let mutable y: uintptr = 0
    x = (y as unsafe::Pointer)
    _ = x
}

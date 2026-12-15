// Copyright 2015 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

module p

import "C" as c

//export FromPkg
export function from_pkg() -> int32 {
    return 1024
}

//export Divu
export function divu(mutable a: uint32, mutable b: uint32) -> uint32 {
    return a / b
}

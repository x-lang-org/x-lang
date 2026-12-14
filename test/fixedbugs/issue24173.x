// compile
// Copyright 2018 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// X 0.0.1 — test/fixedbugs/issue24173.x
module p

alias ArrayAlias = [integer; 10]

alias MapAlias = {integer: integer}

alias SliceAlias = [integer]

alias StructAlias = struct {}

export function exported() {
    _ = ArrayAlias::zero()
    _ = MapAlias::new()
    _ = nil as SliceAlias
    _ = StructAlias {}
}

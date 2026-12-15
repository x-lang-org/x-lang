// Copyright 2022 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// X 0.0.2 — src/cmd/cgo/internal/test/issue52611a/b.x
module issue52611a

import "C" as c

export function get_x2(foo: &c::Struct_Foo) -> int32 {
    return foo.x as int32
}

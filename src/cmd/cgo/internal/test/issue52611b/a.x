// Copyright 2022 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// Translated from go1.27.5 src/cmd/cgo/internal/test/issue52611b/a.go
module issue52611b

import "C" as c

export function get_x1(bar: &c::Struct_Bar) -> int32 {
    return bar.x as int32
}

// Copyright 2020 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// X 0.0.1 — src/cmd/cgo/internal/test/issue41761a/a.x
module issue41761a

import "C" as c

export struct T {
    export x: &c::S41761,
}

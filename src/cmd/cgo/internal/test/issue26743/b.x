// Copyright 2018 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// X 0.0.1 — src/cmd/cgo/internal/test/issue26743/b.x
module issue26743

import "C" as c

export let mutable v2: c::Uint

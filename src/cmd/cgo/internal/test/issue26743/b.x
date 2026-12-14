// Copyright 2018 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// Translated from go1.27.5 src/cmd/cgo/internal/test/issue26743/b.go
module issue26743

import "C" as c

export let mutable v2: c::Uint = any::zero()

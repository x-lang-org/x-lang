// Copyright 2020 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// Translated from go1.27.5 src/cmd/cgo/internal/test/issue42495.go
module cgotest

import "C" as c

//export Issue42495A
export function issue42495_a(_: c::T42495A) {
}

//export Issue42495B
export function issue42495_b(_: c::T42495B) {
}

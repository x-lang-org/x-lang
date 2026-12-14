// Copyright 2019 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.
//go:build cgo
// Issue 30527: function call rewriting casts untyped
// constants to int because of ":=" usage.

// Translated from go1.27.5 src/cmd/cgo/internal/test/issue30527.go
module cgotest

import cmd.cgo.internal.test.issue30527

function issue30527_g() {
    issue30527::g(nil)
}

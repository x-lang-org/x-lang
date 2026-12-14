// Copyright 2018 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.
//go:build cgo
// Failed to resolve typedefs consistently.
// No runtime test; just make sure it compiles.

// Translated from go1.27.5 src/cmd/cgo/internal/test/issue27340.go
module cgotest

import cmd.cgo.internal.test.issue27340

let issue27340_var = issue27340::issue27340_go_func

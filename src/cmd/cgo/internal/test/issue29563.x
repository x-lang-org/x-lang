// Copyright 2019 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.
//go:build cgo && !windows
// Issue 29563: internal linker fails on duplicate weak symbols.
// No runtime test; just make sure it compiles.

// Translated from go1.27.5 src/cmd/cgo/internal/test/issue29563.go
module cgotest

import cmd.cgo.internal.test.issue29563 as _

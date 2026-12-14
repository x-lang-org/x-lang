// Copyright 2010 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.
//go:build netbsd

// Translated from go1.27.5 src/runtime/cgo/netbsd.go
module cgo

import unsafe as _

let mutable environ: uintptr = 0

let mutable progname: uintptr = 0

let mutable ps_strings: uintptr = 0

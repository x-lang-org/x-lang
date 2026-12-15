// Copyright 2010 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.
//x:build netbsd

// X 0.0.2 — src/runtime/cgo/netbsd.x
module cgo

import unsafe as _

let mutable environ: uintptr

let mutable progname: uintptr

let mutable ps_strings: uintptr

//x:linkname environ environ
//x:linkname progname __progname
//x:linkname ps_strings __ps_strings

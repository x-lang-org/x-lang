// Copyright 2010 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.
//x:build freebsd

// X 0.0.2 — src/runtime/cgo/freebsd.x
module cgo

import unsafe as _

let mutable environ: uintptr

let mutable progname: uintptr

//x:linkname environ environ
//x:linkname progname __progname
//x:cgo_export_dynamic environ
//x:cgo_export_dynamic __progname

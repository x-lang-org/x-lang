// Copyright 2010 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.
//go:build freebsd

// Translated from go1.27.5 src/runtime/cgo/freebsd.go
module cgo

import unsafe as _

let mutable environ: uintptr

let mutable progname: uintptr

//go:linkname environ environ
//go:linkname progname __progname
//go:cgo_export_dynamic environ
//go:cgo_export_dynamic __progname

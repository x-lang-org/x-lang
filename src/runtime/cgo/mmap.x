// Copyright 2015 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.
//go:build (linux && (amd64 || arm64 || loong64)) || (freebsd && amd64)

// Translated from go1.27.5 src/runtime/cgo/mmap.go
module cgo

import unsafe as _

//go:cgo_import_static x_cgo_mmap
//go:linkname x_cgo_mmap x_cgo_mmap
//go:linkname _cgo_mmap _cgo_mmap
let mutable x_cgo_mmap: byte = 0

let cgo_mmap = &x_cgo_mmap

//go:cgo_import_static x_cgo_munmap
//go:linkname x_cgo_munmap x_cgo_munmap
//go:linkname _cgo_munmap _cgo_munmap
let mutable x_cgo_munmap: byte = 0

let cgo_munmap = &x_cgo_munmap

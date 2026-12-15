// Copyright 2015 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.
//x:build (linux && (amd64 || arm64 || loong64)) || (freebsd && amd64)

// X 0.0.2 — src/runtime/cgo/mmap.x
module cgo

import unsafe as _

//x:cgo_import_static x_cgo_mmap
//x:linkname x_cgo_mmap x_cgo_mmap
//x:linkname cgo_mmap _cgo_mmap
let mutable x_cgo_mmap: byte

let cgo_mmap = &x_cgo_mmap

//x:cgo_import_static x_cgo_munmap
//x:linkname x_cgo_munmap x_cgo_munmap
//x:linkname cgo_munmap _cgo_munmap
let mutable x_cgo_munmap: byte

let cgo_munmap = &x_cgo_munmap

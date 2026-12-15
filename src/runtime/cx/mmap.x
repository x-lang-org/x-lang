// Copyright 2015 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.
//x:build (linux && (amd64 || arm64 || loong64)) || (freebsd && amd64)

// X 0.0.3 — src/runtime/cx/mmap.x
module cx

import unsafe as _

//x:cx_import_static x_cx_mmap
//x:linkname x_cx_mmap x_cx_mmap
//x:linkname cx_mmap _cx_mmap
let mutable x_cx_mmap: byte

let cx_mmap = &x_cx_mmap

//x:cx_import_static x_cx_munmap
//x:linkname x_cx_munmap x_cx_munmap
//x:linkname cx_munmap _cx_munmap
let mutable x_cx_munmap: byte

let cx_munmap = &x_cx_munmap

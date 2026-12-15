// Copyright 2016 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.
//x:build (linux && (386 || amd64 || arm64 || loong64 || ppc64 || ppc64le)) || (freebsd && amd64)

// X 0.0.2 — src/runtime/cgo/sigaction.x
module cgo

import unsafe as _

//x:cgo_import_static x_cgo_sigaction
//x:linkname x_cgo_sigaction x_cgo_sigaction
//x:linkname cgo_sigaction _cgo_sigaction
let mutable x_cgo_sigaction: byte

let cgo_sigaction = &x_cgo_sigaction

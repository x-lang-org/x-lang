// Copyright 2016 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.
//x:build (linux && (386 || amd64 || arm64 || loong64 || ppc64 || ppc64le)) || (freebsd && amd64)

// X 0.0.3 — src/runtime/cx/sigaction.x
module cx

import unsafe as _

//x:cx_import_static x_cx_sigaction
//x:linkname x_cx_sigaction x_cx_sigaction
//x:linkname cx_sigaction _cx_sigaction
let mutable x_cx_sigaction: byte

let cx_sigaction = &x_cx_sigaction

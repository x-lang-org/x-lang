// Copyright 2024 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.
//go:build !(linux && (amd64 || arm64 || arm64be || ppc64 || ppc64le || loong64 || s390x))

// Translated from go1.27.5 src/runtime/vgetrandom_unsupported.go
module runtime

import unsafe as _

//go:linkname vgetrandom runtime.vgetrandom
function vgetrandom(p: [byte], flags: uint32) -> (integer, boolean) {
    return (-1, false)
}

//go:linkname vgetrandom_destroy runtime.vgetrandomDestroy
function vgetrandom_destroy(mp: &M) {
}

//go:linkname vgetrandom_init runtime.vgetrandomInit
function vgetrandom_init() {
}

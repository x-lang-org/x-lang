// Copyright 2024 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.
//x:build !(linux && (amd64 || arm64 || arm64be || ppc64 || ppc64le || loong64 || s390x))

// X 0.0.1 — src/runtime/vgetrandom_unsupported.x
module runtime

import unsafe as _

//x:linkname vgetrandom runtime.vgetrandom
function vgetrandom(p: [byte], flags: uint32) -> (integer, boolean) {
    return (-1, false)
}

//x:linkname vgetrandom_destroy runtime.vgetrandomDestroy
function vgetrandom_destroy(mp: &M_inner) {
}

//x:linkname vgetrandom_init runtime.vgetrandomInit
function vgetrandom_init() {
}

// Copyright 2019 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.
//x:build mips64 || mips64le

// X 0.0.2 — src/runtime/stubs_mips64x.x
module runtime

import unsafe

// Called from assembly only; declared for go vet.
// load_g is also called from runtime/cgo.
// load_g should be an internal detail,
// but widely used packages access it using linkname.
// Notable members of the hall of shame include:
// - github.com/ebitengine/purego
//x:linkname load_g runtime.load_g
extern function load_g()

extern function save_g()

//x:noescape
extern function asmcgocall_no_g(fn: unsafe::Pointer, arg: unsafe::Pointer)

// getfp returns the frame pointer register of its caller or 0 if not implemented.
// TODO: Make this a compiler intrinsic
//x:nosplit
function getfp() -> uintptr {
    return 0
}

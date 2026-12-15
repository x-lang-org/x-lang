// Copyright 2018 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// X 0.0.2 — src/runtime/stubs_arm.x
module runtime

import unsafe

// Called from compiler-generated code; declared for go vet.
extern function udiv()

//x:linkname div runtime._div
extern function div()

//x:linkname divu runtime._divu
extern function divu()

//x:linkname mod runtime._mod
extern function mod()

//x:linkname modu runtime._modu
extern function modu()

// Called from assembly only; declared for go vet.
// load_g is also called from runtime/cgo.
// load_g should be an internal detail,
// but widely used packages access it using linkname.
// Notable members of the hall of shame include:
// - github.com/ebitengine/purego
//x:linkname load_g runtime.load_g
extern function load_g()

extern function save_g()

extern function emptyfunc()

//x:linkname initcgo runtime._initcgo
extern function initcgo()

extern function read_tls_fallback()

//x:linkname usplit_r0 runtime.usplitR0
extern function usplit_r0()

//x:noescape
extern function asmcgocall_no_g(fn: unsafe::Pointer, arg: unsafe::Pointer)

// getfp returns the frame pointer register of its caller or 0 if not implemented.
// TODO: Make this a compiler intrinsic
//x:nosplit
function getfp() -> uintptr {
    return 0
}

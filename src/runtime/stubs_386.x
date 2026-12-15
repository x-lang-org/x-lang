// Copyright 2018 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// X 0.0.2 — src/runtime/stubs_386.x
module runtime

import unsafe

extern function float64touint32(a: float) -> uint32

extern function uint32tofloat64(a: uint32) -> float

// stackcheck checks that SP is in range [g->stack.lo, g->stack.hi).
extern function stackcheck()

// Called from assembly only; declared for go vet.
extern function setldt(slot: uintptr, base: unsafe::Pointer, size: uintptr)

extern function emptyfunc()

//x:noescape
extern function asmcgocall_no_g(fn: unsafe::Pointer, arg: unsafe::Pointer)

// getfp returns the frame pointer register of its caller or 0 if not implemented.
// TODO: Make this a compiler intrinsic
//x:nosplit
function getfp() -> uintptr {
    return 0
}

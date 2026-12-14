// Copyright 2018 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// Translated from go1.27.5 src/runtime/stubs_amd64.go
module runtime

import unsafe

// Called from compiled code; declared for vet; do NOT call from Go.
extern function gc_write_barrier_cx()

extern function gc_write_barrier_dx()

extern function gc_write_barrier_bx()

extern function gc_write_barrier_bp()

extern function gc_write_barrier_si()

extern function gc_write_barrier_r8()

extern function gc_write_barrier_r9()

// stackcheck checks that SP is in range [g->stack.lo, g->stack.hi).
extern function stackcheck()

// Called from assembly only; declared for go vet.
extern function settls()

// Retpolines, used by -spectre=ret flag in cmd/asm, cmd/compile.
extern function retpoline_ax()

extern function retpoline_cx()

extern function retpoline_dx()

extern function retpoline_bx()

extern function retpoline_bp()

extern function retpoline_si()

extern function retpoline_di()

extern function retpoline_r8()

extern function retpoline_r9()

extern function retpoline_r10()

extern function retpoline_r11()

extern function retpoline_r12()

extern function retpoline_r13()

extern function retpoline_r14()

extern function retpoline_r15()

//go:noescape
extern function asmcgocall_no_g(fn: unsafe::Pointer, arg: unsafe::Pointer)

//go:systemstack
extern function asmcgocall_landingpad()

// Used by reflectcall and the reflect package.
// Spills/loads arguments in registers to/from an internal/abi.RegArgs
// respectively. Does not follow the Go ABI.
//go:linknamestd spillArgs
extern function spill_args()

//go:linknamestd unspillArgs
extern function unspill_args()

// getfp returns the frame pointer register of its caller or 0 if not implemented.
// TODO: Make this a compiler intrinsic
extern function getfp() -> uintptr

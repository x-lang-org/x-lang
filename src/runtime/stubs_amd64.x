// Copyright 2018 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// X 0.0.2 — src/runtime/stubs_amd64.x
module runtime

import unsafe

//x:linkname gc_write_barrier_cx runtime.gcWriteBarrierCX
// Called from compiled code; declared for vet; do NOT call from Go.
extern function gc_write_barrier_cx()

//x:linkname gc_write_barrier_dx runtime.gcWriteBarrierDX
extern function gc_write_barrier_dx()

//x:linkname gc_write_barrier_bx runtime.gcWriteBarrierBX
extern function gc_write_barrier_bx()

//x:linkname gc_write_barrier_bp runtime.gcWriteBarrierBP
extern function gc_write_barrier_bp()

//x:linkname gc_write_barrier_si runtime.gcWriteBarrierSI
extern function gc_write_barrier_si()

//x:linkname gc_write_barrier_r8 runtime.gcWriteBarrierR8
extern function gc_write_barrier_r8()

//x:linkname gc_write_barrier_r9 runtime.gcWriteBarrierR9
extern function gc_write_barrier_r9()

// stackcheck checks that SP is in range [g->stack.lo, g->stack.hi).
extern function stackcheck()

// Called from assembly only; declared for go vet.
extern function settls()

//x:linkname retpoline_ax runtime.retpolineAX
// Retpolines, used by -spectre=ret flag in cmd/asm, cmd/compile.
extern function retpoline_ax()

//x:linkname retpoline_cx runtime.retpolineCX
extern function retpoline_cx()

//x:linkname retpoline_dx runtime.retpolineDX
extern function retpoline_dx()

//x:linkname retpoline_bx runtime.retpolineBX
extern function retpoline_bx()

//x:linkname retpoline_bp runtime.retpolineBP
extern function retpoline_bp()

//x:linkname retpoline_si runtime.retpolineSI
extern function retpoline_si()

//x:linkname retpoline_di runtime.retpolineDI
extern function retpoline_di()

//x:linkname retpoline_r8 runtime.retpolineR8
extern function retpoline_r8()

//x:linkname retpoline_r9 runtime.retpolineR9
extern function retpoline_r9()

//x:linkname retpoline_r10 runtime.retpolineR10
extern function retpoline_r10()

//x:linkname retpoline_r11 runtime.retpolineR11
extern function retpoline_r11()

//x:linkname retpoline_r12 runtime.retpolineR12
extern function retpoline_r12()

//x:linkname retpoline_r13 runtime.retpolineR13
extern function retpoline_r13()

//x:linkname retpoline_r14 runtime.retpolineR14
extern function retpoline_r14()

//x:linkname retpoline_r15 runtime.retpolineR15
extern function retpoline_r15()

//x:noescape
extern function asmcgocall_no_g(fn: unsafe::Pointer, arg: unsafe::Pointer)

//x:systemstack
extern function asmcgocall_landingpad()

// Used by reflectcall and the reflect package.
// Spills/loads arguments in registers to/from an internal/abi.RegArgs
// respectively. Does not follow the Go ABI.
//x:linknamestd spill_args runtime.spillArgs
extern function spill_args()

//x:linknamestd unspill_args runtime.unspillArgs
extern function unspill_args()

// getfp returns the frame pointer register of its caller or 0 if not implemented.
// TODO: Make this a compiler intrinsic
extern function getfp() -> uintptr

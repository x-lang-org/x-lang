// Copyright 2014 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.
//go:build ignore
// 
// Input to cgo -cdefs
// 
// GOARCH=ppc64 cgo -cdefs defs_linux.go defs3_linux.go > defs_linux_ppc64.h
// 

// Translated from go1.27.5 src/runtime/defs3_linux.go
module runtime

import "C" as c

export const O_RDONLY = c::o_rdonly

export const O_CLOEXEC = c::o_cloexec

export const SA_RESTORER = 0

export type Usigset = c::Sigset_t

// types used in sigcontext
export type Ptregs = c::Struct_pt_regs

export type Gregset = c::Elf_gregset_t

export type FPregset = c::Elf_fpregset_t

export type Vreg = c::Elf_vrreg_t

export type StackT = c::Stack_t

// PPC64 uses sigcontext in place of mcontext in ucontext.
// see https://git.kernel.org/cgit/linux/kernel/git/torvalds/linux.git/tree/arch/powerpc/include/uapi/asm/ucontext.h
export type Sigcontext = c::Struct_sigcontext

export type Ucontext = c::Struct_ucontext

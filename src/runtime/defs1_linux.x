// Copyright 2009 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.
//go:build ignore
// 
// Input to cgo -cdefs
// 
// GOARCH=amd64 cgo -cdefs defs.go defs1.go >amd64/defs.h
// 

// Translated from go1.27.5 src/runtime/defs1_linux.go
module runtime

import "C" as c

export const O_RDONLY = c::o_rdonly

export const O_NONBLOCK = c::o_nonblock

export const O_CLOEXEC = c::o_cloexec

export const SA_RESTORER = c::sa_restorer

export type Usigset = c::Sigset_t

export type Fpxreg = c::Struct__libc_fpxreg

export type Xmmreg = c::Struct__libc_xmmreg

export type Fpstate = c::Struct__libc_fpstate

export type Fpxreg1 = c::Struct__fpxreg

export type Xmmreg1 = c::Struct__xmmreg

export type Fpstate1 = c::Struct__fpstate

export type Fpreg1 = c::Struct__fpreg

export type StackT = c::Stack_t

export type Mcontext = c::Mcontext_t

export type Ucontext = c::Ucontext_t

export type Sigcontext = c::Struct_sigcontext

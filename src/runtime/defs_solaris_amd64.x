// Copyright 2014 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.
//go:build ignore
// 
// Input to cgo.
// 
// GOARCH=amd64 go tool cgo -cdefs defs_solaris.go defs_solaris_amd64.go >defs_solaris_amd64.h
// 

// Translated from go1.27.5 src/runtime/defs_solaris_amd64.go
module runtime

import "C" as c

export const REG_RDI = c::reg_rdi

export const REG_RSI = c::reg_rsi

export const REG_RDX = c::reg_rdx

export const REG_RCX = c::reg_rcx

export const REG_R8 = c::reg_r8

export const REG_R9 = c::reg_r9

export const REG_R10 = c::reg_r10

export const REG_R11 = c::reg_r11

export const REG_R12 = c::reg_r12

export const REG_R13 = c::reg_r13

export const REG_R14 = c::reg_r14

export const REG_R15 = c::reg_r15

export const REG_RBP = c::reg_rbp

export const REG_RBX = c::reg_rbx

export const REG_RAX = c::reg_rax

export const REG_GS = c::reg_gs

export const REG_FS = c::reg_fs

export const REG_ES = c::reg_es

export const REG_DS = c::reg_ds

export const REG_TRAPNO = c::reg_trapno

export const REG_ERR = c::reg_err

export const REG_RIP = c::reg_rip

export const REG_CS = c::reg_cs

export const REG_RFLAGS = c::reg_rfl

export const REG_RSP = c::reg_rsp

export const REG_SS = c::reg_ss

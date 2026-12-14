// Copyright 2009 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.
//go:build ignore
// 
// Input to cgo.
// 
// GOARCH=386 go tool cgo -cdefs defs_netbsd.go defs_netbsd_386.go >defs_netbsd_386.h
// 

// Translated from go1.27.5 src/runtime/defs_netbsd_386.go
module runtime

import "C" as c

export const REG_GS = c::reg_gs

export const REG_FS = c::reg_fs

export const REG_ES = c::reg_es

export const REG_DS = c::reg_ds

export const REG_EDI = c::reg_edi

export const REG_ESI = c::reg_esi

export const REG_EBP = c::reg_ebp

export const REG_ESP = c::reg_esp

export const REG_EBX = c::reg_ebx

export const REG_EDX = c::reg_edx

export const REG_ECX = c::reg_ecx

export const REG_EAX = c::reg_eax

export const REG_TRAPNO = c::reg_trapno

export const REG_ERR = c::reg_err

export const REG_EIP = c::reg_eip

export const REG_CS = c::reg_cs

export const REG_EFL = c::reg_efl

export const REG_UESP = c::reg_uesp

export const REG_SS = c::reg_ss

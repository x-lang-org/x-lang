// Copyright 2013 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.
//go:build ignore
// 
// Input to cgo.
// 
// GOARCH=arm go tool cgo -cdefs defs_netbsd.go defs_netbsd_arm.go >defs_netbsd_arm.h
// 

// Translated from go1.27.5 src/runtime/defs_netbsd_arm.go
module runtime

import "C" as c

export const REG_R0 = c::reg_r0

export const REG_R1 = c::reg_r1

export const REG_R2 = c::reg_r2

export const REG_R3 = c::reg_r3

export const REG_R4 = c::reg_r4

export const REG_R5 = c::reg_r5

export const REG_R6 = c::reg_r6

export const REG_R7 = c::reg_r7

export const REG_R8 = c::reg_r8

export const REG_R9 = c::reg_r9

export const REG_R10 = c::reg_r10

export const REG_R11 = c::reg_r11

export const REG_R12 = c::reg_r12

export const REG_R13 = c::reg_r13

export const REG_R14 = c::reg_r14

export const REG_R15 = c::reg_r15

export const REG_CPSR = c::reg_cpsr

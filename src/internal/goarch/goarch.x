// Copyright 2021 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.
// package goarch contains GOARCH-specific constants.

// Translated from go1.27.5 src/internal/goarch/goarch.go
module goarch

// ArchFamilyType represents a family of one or more related architectures.
// For example, ppc64 and ppc64le are both members of the PPC64 family.
export type ArchFamilyType = integer

export const AMD64: ArchFamilyType = 0

export const ARM: ArchFamilyType = 1

export const ARM64: ArchFamilyType = 2

export const I386: ArchFamilyType = 3

export const LOONG64: ArchFamilyType = 4

export const MIPS: ArchFamilyType = 5

export const MIPS64: ArchFamilyType = 6

export const PPC64: ArchFamilyType = 7

export const RISCV64: ArchFamilyType = 8

export const S390_X: ArchFamilyType = 9

export const WASM: ArchFamilyType = 10

// PTR_SIZE is the size of a pointer in bytes - unsafe.Sizeof(uintptr(0)) but as an ideal constant.
// It is also the size of the machine's native word size (that is, 4 on 32-bit systems, 8 on 64-bit).
export const PTR_SIZE = 4 << (~(0 as uintptr) >> 63)

// PTR_BITS is bit width of a pointer.
export const PTR_BITS = PTR_SIZE * 8

// ARCH_FAMILY is the architecture family (AMD64, ARM, ...)
export const ARCH_FAMILY: ArchFamilyType = ARCH_FAMILY_inner

// BIG_ENDIAN reports whether the architecture is big-endian.
export const BIG_ENDIAN = IS_ARMBE | IS_ARM64BE | IS_MIPS | IS_MIPS64 | IS_PPC | IS_PPC64 | IS_S390 | IS_S390X | IS_SPARC | IS_SPARC64 == 1

// DEFAULT_PHYS_PAGE_SIZE is the default physical page size.
export const DEFAULT_PHYS_PAGE_SIZE = DEFAULT_PHYS_PAGE_SIZE_inner

// PC_QUANTUM is the minimal unit for a program counter (1 on x86, 4 on most other systems).
// The various PC tables record PC deltas pre-divided by PCQuantum.
export const PC_QUANTUM = PC_QUANTUM_inner

// INT64_ALIGN is the required alignment for a 64-bit integer (4 on 32-bit systems, 8 on 64-bit).
export const INT64_ALIGN = PTR_SIZE

// MIN_FRAME_SIZE is the size of the system-reserved words at the bottom
// of a frame (just above the architectural stack pointer).
// It is zero on x86 and PtrSize on most non-x86 (LR-based) systems.
// On PowerPC it is larger, to cover three more reserved words:
// the compiler word, the link editor word, and the TOC save word.
export const MIN_FRAME_SIZE = MIN_FRAME_SIZE_inner

// STACK_ALIGN is the required alignment of the SP register.
// The stack must be at least word aligned, but some architectures require more.
export const STACK_ALIGN = STACK_ALIGN_inner

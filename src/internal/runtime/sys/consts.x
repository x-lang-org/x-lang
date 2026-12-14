// Copyright 2014 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// Translated from go1.27.5 src/internal/runtime/sys/consts.go
module sys

import internal.goarch
import internal.goos

// AIX and OpenBSD require a larger stack for syscalls.
// The race build also needs more stack. See issue 54291.
// This arithmetic must match that in cmd/internal/objabi/stack.go:stackGuardMultiplier.
export const STACK_GUARD_MULTIPLIER = 1 + goos::IS_AIX + goos::IS_OPENBSD + IS_RACE

// DEFAULT_PHYS_PAGE_SIZE is the default physical page size.
export const DEFAULT_PHYS_PAGE_SIZE = goarch::DEFAULT_PHYS_PAGE_SIZE

// PC_QUANTUM is the minimal unit for a program counter (1 on x86, 4 on most other systems).
// The various PC tables record PC deltas pre-divided by PCQuantum.
export const PC_QUANTUM = goarch::PC_QUANTUM

// INT64_ALIGN is the required alignment for a 64-bit integer (4 on 32-bit systems, 8 on 64-bit).
export const INT64_ALIGN = goarch::PTR_SIZE

// MIN_FRAME_SIZE is the size of the system-reserved words at the bottom
// of a frame (just above the architectural stack pointer).
// It is zero on x86 and PtrSize on most non-x86 (LR-based) systems.
// On PowerPC it is larger, to cover three more reserved words:
// the compiler word, the link editor word, and the TOC save word.
export const MIN_FRAME_SIZE = goarch::MIN_FRAME_SIZE

// STACK_ALIGN is the required alignment of the SP register.
// The stack must be at least word aligned, but some architectures require more.
export const STACK_ALIGN = goarch::STACK_ALIGN

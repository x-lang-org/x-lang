// Copyright 2020 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// Translated from go1.27.5 src/internal/abi/abi_amd64.go
module abi

// RAX, RBX, RCX, RDI, RSI, R8, R9, R10, R11.
export const INT_ARG_REGS = 9

// X0 -> X14.
export const FLOAT_ARG_REGS = 15

// We use SSE2 registers which support 64-bit float operations.
export const EFFECTIVE_FLOAT_REG_SIZE = 8

// Copyright 2021 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// Translated from go1.27.5 src/internal/abi/abi_arm64.go
module abi

// R0 - R15.
export const INT_ARG_REGS = 16

// F0 - F15.
export const FLOAT_ARG_REGS = 16

export const EFFECTIVE_FLOAT_REG_SIZE = 8

// Copyright 2021 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.
//go:build ppc64 || ppc64le

// Translated from go1.27.5 src/internal/abi/abi_ppc64x.go
module abi

// R3 - R10, R14 - R17.
export const INT_ARG_REGS = 12

// F1 - F12.
export const FLOAT_ARG_REGS = 12

export const EFFECTIVE_FLOAT_REG_SIZE = 8

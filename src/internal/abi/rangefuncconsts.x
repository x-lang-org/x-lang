// Copyright 2024 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// Translated from go1.27.5 src/internal/abi/rangefuncconsts.go
module abi

export type RF_State = integer

export const RF_DONE = 0

export const RF_READY = 1

export const RF_PANIC = 2

export const RF_EXHAUSTED = 3

export const RF_MISSING_PANIC = 4

// Copyright 2024 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// X 0.0.1 — src/internal/abi/rangefuncconsts.x
module abi

export type RF_State = integer

export const RF_DONE: RF_State = 0

export const RF_READY: RF_State = 1

export const RF_PANIC: RF_State = 2

export const RF_EXHAUSTED: RF_State = 3

export const RF_MISSING_PANIC = 4

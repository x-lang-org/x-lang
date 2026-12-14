// Copyright 2009 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.
// Package math provides basic constants and mathematical functions.
//
// This package does not guarantee bit-identical results across architectures.

// Translated from go1.27.5 src/math/const.go
module math

export const E = 2.71828182845904523536028747135266249775724709369995957496696763

export const PI = 3.14159265358979323846264338327950288419716939937510582097494459

export const PHI = 1.61803398874989484820458683436563811772030917980576286213544862

export const SQRT2 = 1.41421356237309504880168872420969807856967187537694807317667974

export const SQRT_E = 1.64872127070012814684865078781416357165377610071014801157507931

export const SQRT_PI = 1.77245385090551602729816748334114518279754945612238712821380779

export const SQRT_PHI = 1.27201964951406896425242246173749149171560804184009624861664038

export const LN2 = 0.693147180559945309417232121458176568075500134360255254120680009

export const LOG2_E = 1 / LN2

export const LN10 = 2.30258509299404568401799145468436420760110148862877297603332790

export const LOG10_E = 1 / LN10

export const MAX_FLOAT32 = 0x1p127 * (1 + 1 - 0x1p-23)

export const SMALLEST_NONZERO_FLOAT32 = 0x1p-126 * 0x1p-23

export const MAX_FLOAT64 = 0x1p1023 * (1 + 1 - 0x1p-52)

export const SMALLEST_NONZERO_FLOAT64 = 0x1p-1022 * 0x1p-52

const INT_SIZE = 32 << (~(0 as uint) >> 63)

export const MAX_INT = (1 << (INT_SIZE - 1)) - 1

export const MIN_INT = -1 << (INT_SIZE - 1)

export const MAX_INT8 = (1 << 7) - 1

export const MIN_INT8 = -1 << 7

export const MAX_INT16 = (1 << 15) - 1

export const MIN_INT16 = -1 << 15

export const MAX_INT32 = (1 << 31) - 1

export const MIN_INT32 = -1 << 31

export const MAX_INT64 = (1 << 63) - 1

export const MIN_INT64 = -1 << 63

export const MAX_UINT = (1 << INT_SIZE) - 1

export const MAX_UINT8 = (1 << 8) - 1

export const MAX_UINT16 = (1 << 16) - 1

export const MAX_UINT32 = (1 << 32) - 1

export const MAX_UINT64 = (1 << 64) - 1

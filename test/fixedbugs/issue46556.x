// compile
// Copyright 2021 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// X 0.0.1 — test/fixedbugs/issue46556.x
module p

export alias A = any

export interface B {}

// Test that embedding both anonymous and defined types is supported.
export interface C extends A, B {}

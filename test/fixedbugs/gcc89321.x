// compile
// Copyright 2019 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.
// https://gcc.gnu.org/PR89321
// gccgo compiler crash building map literals with a zero-sized value type.

// X 0.0.1 — test/fixedbugs/gcc89321.x
module p

export type M = {byte: struct {}}

export let m1 = { 1: struct {}, 2: struct {}, 3: struct {} }

export let m2 = { 1: struct {}, 2: struct {} }

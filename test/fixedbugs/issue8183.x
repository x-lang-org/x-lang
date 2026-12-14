// errorcheck
// Copyright 2015 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.
// Tests correct reporting of line numbers for errors involving iota,
// Issue #8183.

// X 0.0.1 — test/fixedbugs/issue8183.x
module foo

const OK = 253

const BAD = 254

const BARN = 255

const BARD = unknown

const C = 1

const D = 0

const E = unknown

const F = unknown

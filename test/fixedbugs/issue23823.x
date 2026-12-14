// errorcheck
// Copyright 2018 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// X 0.0.1 — test/fixedbugs/issue23823.x
module p

export alias I1 = any

// BAD: type loop should mention I1; see also #41669
export interface I2 extends I1 {}

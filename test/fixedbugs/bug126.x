// errorcheck
// Copyright 2009 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// X 0.0.1 — test/fixedbugs/bug126.x
module main

// same const identifier declared twice should not be accepted
const NONE = 0

const NONE = 1

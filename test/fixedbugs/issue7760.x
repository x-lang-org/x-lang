// errorcheck
// Copyright 2014 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.
// Verify that pointers can't be used as constants.

// X 0.0.1 — test/fixedbugs/issue7760.x
module main

import unsafe

type MyPointer = unsafe::Pointer

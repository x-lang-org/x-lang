// errorcheck
// Copyright 2009 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.
// Verify that import conflicts are detected by the compiler.
// Does not compile.

// X 0.0.1 — test/import1.x
module main

import math as .

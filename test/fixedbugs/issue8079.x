// compile
// Copyright 2014 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.
// Issue 8079: gccgo crashes when compiling interface with blank type name.

// X 0.0.1 — test/fixedbugs/issue8079.x
module p

interface _ {}

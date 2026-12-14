// errorcheck
// Copyright 2009 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.
// Used to crash
// https://golang.org/issue/204

// X 0.0.1 — test/fixedbugs/bug217.x
module main

extern function x()

extern function (a: B).x()

type B = integer

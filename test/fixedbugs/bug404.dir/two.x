// Copyright 2012 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.
// The gccgo compiler would fail on the import statement.
// two.go:10:13: error: use of undefined type ‘one.T2’

// X 0.0.1 — test/fixedbugs/bug404.dir/two.x
module two

import "./one"

export let mutable v: one::T3

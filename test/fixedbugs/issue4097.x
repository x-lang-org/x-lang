// errorcheck
// Copyright 2012 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// X 0.0.1 — test/fixedbugs/issue4097.x
module foo

let mutable s: [[integer; 10]]

const M = s[s.length() - 1].length()

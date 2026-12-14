// errorcheck
// Copyright 2014 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.
// Issue 7538: blank (_) labels handled incorrectly

// X 0.0.1 — test/fixedbugs/issue7538a.x
module p

function f() {
    label '_:
    label '_:
    jump '_
}

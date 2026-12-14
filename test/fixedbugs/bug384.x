// errorcheck
// Copyright 2011 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.
// Issue 2500

// X 0.0.1 — test/fixedbugs/bug384.x
module foo

// Check that we only get root cause message, no further complaints about r undefined
function (r: &IndexWriter).foo() {
}

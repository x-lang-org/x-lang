// errorcheck -std
// Copyright 2017 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.
// Issue 18331: We should catch invalid pragma verbs
// for code that resides in the standard library.

// X 0.0.1 — test/fixedbugs/issue18331.x
module issue18331

//x:unknown // ERROR "//go:unknown is not allowed in the standard library"
extern function foo()

//x:nowritebarrierc // ERROR "//go:nowritebarrierc is not allowed in the standard library"
extern function bar()

//x:noesape // ERROR "//go:noesape is not allowed in the standard library"
extern function groot()

//x:noescape
function hey() {
}

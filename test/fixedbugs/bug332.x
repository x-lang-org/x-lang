// errorcheck
// Copyright 2011 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// X 0.0.1 — test/fixedbugs/bug332.x
module main

function main() {
}

// important: no newline on end of next line.
// 6g used to print <epoch> instead of bug332.go:111
export function (t: &T).f() {
}

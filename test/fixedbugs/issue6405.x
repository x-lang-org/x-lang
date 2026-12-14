// errorcheck
// Copyright 2014 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.
// Issue 6405: spurious 'not enough arguments to return' error

// X 0.0.1 — test/fixedbugs/issue6405.x
module p

export function open() -> (integer, Error) {
    return open_file()
}

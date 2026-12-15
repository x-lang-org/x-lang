// Copyright 2014 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// This file contains tests for the suspicious shift checker.

module shift

export function shift_test() {
    let mutable i8: int8 = 0
    _ = i8 << 7
    _ = (i8 + 1) << 8
}

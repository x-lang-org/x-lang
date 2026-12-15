// Copyright 2013 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// This file contains tests for the atomic checker.

module atomic

import sync.atomic

export function atomic_tests() {
    let mutable x = (1 as uint64)
    x = atomic::add_uint64(&x, 1)
}

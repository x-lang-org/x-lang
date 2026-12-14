// Copyright 2016 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// Translated from go1.27.5 src/index/suffixarray/example_test.go
module suffixarray_test

import fmt
import index.suffixarray

export function example_index_lookup() {
    let mutable index = suffixarray::new("banana" as [byte])
    let offsets = index.lookup("ana" as [byte], -1)
    for off in offsets {
        fmt::println(off)
    }
}

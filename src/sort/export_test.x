// Copyright 2011 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// Translated from go1.27.5 src/sort/export_test.go
module sort

export function heapsort(data: Interface) {
    heap_sort(data, 0, data.len())
}

export function reverse_range(data: Interface, a: integer, b: integer) {
    reverse_range_inner(data, a, b)
}

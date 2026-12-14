// Copyright 2018 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// Translated from go1.27.5 src/internal/fmtsort/export_test.go
module fmtsort

import reflect

export function compare(a: reflect::Value, b: reflect::Value) -> integer {
    return compare_inner(a, b)
}

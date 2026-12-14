// Copyright 2025 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// X 0.0.1 — src/go/token/export_test.x
module token

export function search_ints(a: [integer], x: integer) -> integer {
    return search_ints_inner(a, x)
}

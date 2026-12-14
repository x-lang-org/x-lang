// Copyright 2019 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// X 0.0.1 — test/fixedbugs/issue35586.dir/a.x
module a

export function d(_: string, _: integer) -> (uint64, string) {
    return (101, "bad")
}

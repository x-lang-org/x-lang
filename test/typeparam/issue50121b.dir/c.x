// Copyright 2022 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// X 0.0.1 — test/typeparam/issue50121b.dir/c.x
module c

import "./b"

export function build_int() -> integer {
    return b::int_builder.new()
}

// Copyright 2017 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// X 0.0.1 — test/fixedbugs/issue20682.dir/p.x
module p

import strings

export struct T {}

export function (T).m() {
    strings::has_prefix("", "")
}

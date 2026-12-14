// Copyright 2023 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// X 0.0.1 — test/fixedbugs/issue58339.dir/b.x
module b

import "./a" as a_pkg

export let a = a_pkg::run2()

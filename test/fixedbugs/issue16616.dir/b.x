// Copyright 2016 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// X 0.0.1 — test/fixedbugs/issue16616.dir/b.x
module b

import "./a"

export let mutable v: struct { i: integer }

export let mutable u: struct { export v: a::V, j: integer }

// Copyright 2022 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// X 0.0.1 — test/fixedbugs/issue51291.dir/b.x
module b

import "./a"

export type TypeB = string

export const STR_B: TypeB = a::str_a as TypeB

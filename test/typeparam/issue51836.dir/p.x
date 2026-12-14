// Copyright 2022 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// X 0.0.1 — test/typeparam/issue51836.dir/p.x
module p

import "./aa" as a

export let mutable foo: a::T<integer>

// Copyright 2014 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// X 0.0.1 — test/fixedbugs/issue7648.dir/a.x
module a

const SIN_PI4 = 0.70710678118654752440084436210484903928483593768847

export const A = complex(SIN_PI4, -SIN_PI4)

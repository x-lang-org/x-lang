// Copyright 2010 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// X 0.0.1 — test/fixedbugs/bug306.dir/p1.x
module p1

export type T = Channel<integer>

let x = Channel<T>::new()

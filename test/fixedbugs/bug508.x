// compile
// Copyright 2020 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.
// Gccgo mishandles composite literals of map with type bool.

// X 0.0.1 — test/fixedbugs/bug508.x
module p

export let m = { false: 0, true: 1 }

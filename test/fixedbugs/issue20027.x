// errorcheck
// Copyright 2024 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// X 0.0.1 — test/fixedbugs/issue20027.x
module p

let mutable c1: Channel<[byte; 0x2FFFF]>

let c2 = Channel<[byte; 0x2FFFF]>::new()

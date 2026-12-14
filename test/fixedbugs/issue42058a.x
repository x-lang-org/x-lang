// errorcheck
// Copyright 2020 The Go Authors. All rights reserved.  Use of this
// source code is governed by a BSD-style license that can be found in
// the LICENSE file.

// X 0.0.1 — test/fixedbugs/issue42058a.x
module p

let mutable c: Channel<[byte; 2 << 16]>

export type T = [byte; 1 << 17]

let mutable x: Channel<T>

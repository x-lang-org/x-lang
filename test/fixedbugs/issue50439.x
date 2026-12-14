// compile
// Copyright 2022 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// X 0.0.1 — test/fixedbugs/issue50439.x
module p

let mutable data: [struct { export f: string }]

export let v = data as [struct { export f: string }]

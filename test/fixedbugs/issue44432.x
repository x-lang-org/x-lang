// errorcheck -d=panic
// Copyright 2021 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// X 0.0.1 — test/fixedbugs/issue44432.x
module p

let m = { "a": 1, 1: 1, 2: 2 }

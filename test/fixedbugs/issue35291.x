// errorcheck
// Copyright 2019 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.
// Check error message for duplicated index in slice literal

// X 0.0.1 — test/fixedbugs/issue35291.x
module p

let s = ["", "dup"]

// compile
// Copyright 2014 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.
// /tmp/x.go:5: illegal constant expression: bool == interface {}

// X 0.0.1 — test/fixedbugs/issue7996.x
module p

let m = { nil: struct {}, true: struct {} }

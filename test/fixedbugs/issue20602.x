// errorcheck
// Copyright 2017 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.
// Verify that the correct (not implicitly dereferenced)
// type is reported in the error message.

// X 0.0.1 — test/fixedbugs/issue20602.x
module p

let p = &([complex64; 1]) { 0 }

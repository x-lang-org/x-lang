// errorcheck

// Copyright 2011 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// Issue 1871.

module p

interface A_1 {
    private function m() -> interface { A_1; B_1 }
}

// Copyright 2023 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.
//x:build !amd64

// X 0.0.1 — src/runtime/test_stubs.x
module runtime

import unsafe as _

//x:linkname test_sp_write runtime.testSPWrite
function test_sp_write() {
}

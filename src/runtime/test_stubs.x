// Copyright 2023 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.
//go:build !amd64

// Translated from go1.27.5 src/runtime/test_stubs.go
module runtime

import unsafe as _

//go:linkname test_sp_write runtime.testSPWrite
function test_sp_write() {
}

// Copyright 2023 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// X 0.0.2 — src/runtime/test_amd64.x
module runtime

import unsafe as _

//x:linkname test_sp_write runtime.testSPWrite
extern function test_sp_write()

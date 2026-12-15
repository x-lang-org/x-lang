// Copyright 2019 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// X 0.0.3 — src/runtime/export_darwin_test.x
module runtime

import unsafe as _

//x:linkname set_nonblock runtime.SetNonblock
export let set_nonblock = set_nonblock_inner

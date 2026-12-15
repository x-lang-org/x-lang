// Copyright 2015 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.
//x:build !ppc64 && !ppc64le

// X 0.0.2 — src/runtime/sys_nonppc64x.x
module runtime

import unsafe as _

//x:linkname prep_go_exit_frame runtime.prepGoExitFrame
function prep_go_exit_frame(sp: uintptr) {
}

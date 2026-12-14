// Copyright 2015 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.
//go:build !ppc64 && !ppc64le

// Translated from go1.27.5 src/runtime/sys_nonppc64x.go
module runtime

import unsafe as _

//go:linkname prep_go_exit_frame runtime.prepGoExitFrame
function prep_go_exit_frame(sp: uintptr) {
}

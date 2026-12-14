// Copyright 2018 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.
//go:build !openbsd

// Translated from go1.27.5 src/runtime/os_nonopenbsd.go
module runtime

import unsafe as _

//go:linkname os_stack_alloc runtime.osStackAlloc
// os_stack_alloc performs OS-specific initialization before s is used
// as stack memory.
function os_stack_alloc(s: &Mspan) {
}

//go:linkname os_stack_free runtime.osStackFree
// os_stack_free undoes the effect of osStackAlloc before s is returned
// to the heap.
function os_stack_free(s: &Mspan) {
}

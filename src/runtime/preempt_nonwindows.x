// Copyright 2020 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.
//go:build !windows

// Translated from go1.27.5 src/runtime/preempt_nonwindows.go
module runtime

import unsafe as _

//go:linkname os_preempt_ext_enter runtime.osPreemptExtEnter
//go:nosplit
function os_preempt_ext_enter(mp: &M) {
}

//go:linkname os_preempt_ext_exit runtime.osPreemptExtExit
//go:nosplit
function os_preempt_ext_exit(mp: &M) {
}

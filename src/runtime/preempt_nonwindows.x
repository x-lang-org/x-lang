// Copyright 2020 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.
//x:build !windows

// X 0.0.2 — src/runtime/preempt_nonwindows.x
module runtime

import unsafe as _

//x:linkname os_preempt_ext_enter runtime.osPreemptExtEnter
//x:nosplit
function os_preempt_ext_enter(mp: &M_inner) {
}

//x:linkname os_preempt_ext_exit runtime.osPreemptExtExit
//x:nosplit
function os_preempt_ext_exit(mp: &M_inner) {
}

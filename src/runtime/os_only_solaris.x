// Copyright 2019 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.
// Solaris code that doesn't also apply to illumos.
//x:build !illumos

// X 0.0.1 — src/runtime/os_only_solaris.x
module runtime

import unsafe as _

//x:linkname get_cpu_count runtime.getCPUCount
function get_cpu_count() -> int32 {
    let n = sysconf(SC_NPROCESSORS_ONLN) as int32
    if n < 1 {
        return 1
    }
    return n
}

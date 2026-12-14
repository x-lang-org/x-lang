// Copyright 2019 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.
// Solaris code that doesn't also apply to illumos.
//go:build !illumos

// Translated from go1.27.5 src/runtime/os_only_solaris.go
module runtime

import unsafe as _

//go:linkname get_cpu_count runtime.getCPUCount
function get_cpu_count() -> int32 {
    let n = sysconf(SC_NPROCESSORS_ONLN) as int32
    if n < 1 {
        return 1
    }
    return n
}

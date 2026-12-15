// Copyright 2025 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.
//x:build !linux

// X 0.0.3 — src/runtime/cgroup_stubs.x
module runtime

import unsafe as _

//x:linkname default_gomaxprocs_init runtime.defaultGOMAXPROCSInit
function default_gomaxprocs_init() {
}

//x:linkname default_gomaxprocs_update_godebug runtime.defaultGOMAXPROCSUpdateGODEBUG
function default_gomaxprocs_update_godebug() {
}

//x:linkname default_gomaxprocs runtime.defaultGOMAXPROCS
function default_gomaxprocs(ncpu: int32) -> int32 {
    let mutable procs = ncpu
    if procs <= 0 {
        procs = get_cpu_count()
    }
    return procs
}

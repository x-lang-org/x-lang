// Copyright 2025 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// Translated from go1.27.5 src/runtime/cgroup_linux.go
module runtime

import internal.runtime.cgroup
import unsafe as _

//go:linkname cgroup_scratch runtime.cgroupScratch
// We can't allocate during early initialization when we need to find
// the cgroup. Simply use a fixed global as a scratch parsing buffer.
let mutable cgroup_scratch: [byte; cgroup::SCRATCH_SIZE]

//go:linkname cgroup_ok runtime.cgroupOK
let mutable cgroup_ok: boolean

//go:linkname cgroup_cpu runtime.cgroupCPU
let mutable cgroup_cpu: cgroup::CPU

//go:linkname containermaxprocs_non_default runtime.containermaxprocsNonDefault
// defaultGOMAXPROCSInit runs before internal/godebug init, so we can't
// directly update the GODEBUG counter. Store the result until after
// init runs.
let mutable containermaxprocs_non_default: boolean

let mutable containermaxprocs = &GodebugInc { name: "containermaxprocs" }

//go:linkname default_gomaxprocs_init runtime.defaultGOMAXPROCSInit
// Prepare for defaultGOMAXPROCS.
// Must run after parsedebugvars.
function default_gomaxprocs_init() {
    let (c, err) = cgroup::open_cpu(cgroup_scratch[..])
    if err != nil {
        return
    }
    if debug.containermaxprocs > 0 {
        cgroup_cpu = c
        cgroup_ok = true
        return
    }
    let procs = get_cpu_count()
    let cgroup_procs = adjust_cgroup_gomaxprocs(procs, c)
    if procs != cgroup_procs {
        containermaxprocs_non_default = true
    }
    c.close()
}

//go:linkname default_gomaxprocs_update_godebug runtime.defaultGOMAXPROCSUpdateGODEBUG
// default_gomaxprocs_update_godebug updates the internal/godebug counter for
// container GOMAXPROCS, once internal/godebug is initialized.
function default_gomaxprocs_update_godebug() {
    if containermaxprocs_non_default {
        containermaxprocs.inc_non_default()
    }
}

//go:linkname default_gomaxprocs runtime.defaultGOMAXPROCS
// Return the default value for GOMAXPROCS when it has not been set explicitly.
// ncpu is the optional precomputed value of getCPUCount. If passed as 0,
// defaultGOMAXPROCS will call getCPUCount.
function default_gomaxprocs(ncpu: int32) -> int32 {
    let mutable procs = ncpu
    if procs <= 0 {
        procs = get_cpu_count()
    }
    if not cgroup_ok {
        return procs
    }
    return adjust_cgroup_gomaxprocs(procs, cgroup_cpu)
}

//go:linkname adjust_cgroup_gomaxprocs runtime.adjustCgroupGOMAXPROCS
// Lower procs as necessary for the current cgroup CPU limit.
function adjust_cgroup_gomaxprocs(mutable procs: int32, cpu: cgroup::CPU) -> int32 {
    let (mutable limit, ok, err) = cgroup::read_cpu_limit(cpu)
    if err == nil and ok {
        limit = ceil(limit)
        limit = max(limit, 2)
        if limit as int32 < procs {
            procs = limit as int32
        }
    }
    return procs
}

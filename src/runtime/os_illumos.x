// Copyright 2019 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// Translated from go1.27.5 src/runtime/os_illumos.go
module runtime

import unsafe

let mutable libc_getrctl: LibcFunc

let mutable libc_rctlblk_get_local_action: LibcFunc

let mutable libc_rctlblk_get_local_flags: LibcFunc

let mutable libc_rctlblk_get_value: LibcFunc

let mutable libc_rctlblk_size: LibcFunc

// Return the minimum value seen for the zone CPU cap, or 0 if no cap is
// detected.
function getcpucap() -> uint64 {
    // The resource control block is an opaque object whose size is only
    // known to libc.  In practice, given the contents, it is unlikely to
    // grow beyond 8KB so we'll use a static buffer of that size here.
    const RBLKMAXSIZE = 8 * 1024
    if rctlblk_size() > RBLKMAXSIZE {
        return 0
    }
    let mutable name = "zone.cpu-cap\x00" as [byte]
    let mutable rblk0: [byte; RBLKMAXSIZE] = ([byte; 8192])::zero()
    let mutable rblk1: [byte; RBLKMAXSIZE] = ([byte; 8192])::zero()
    let mutable rblk = &rblk0[0]
    let mutable rblkprev = &rblk1[0]
    let mutable flag: uint32 = RCTL_FIRST
    let mutable capval: uint64 = 0
    loop {
        if getrctl((&name[0]) as unsafe::Pointer, rblkprev as unsafe::Pointer, rblk as unsafe::Pointer, flag) != 0 {
            break
        }
        let lflags = rctlblk_get_local_flags(rblk as unsafe::Pointer)
        let action = rctlblk_get_local_action(rblk as unsafe::Pointer)
        if lflags & RCTL_LOCAL_MAXIMAL == 0 and action == RCTL_LOCAL_DENY {
            let v = rctlblk_get_value(rblk as unsafe::Pointer)
            if capval == 0 or capval > v {
                capval = v
            }
        }
        let t = rblk
        rblk = rblkprev
        rblkprev = t
        flag = RCTL_NEXT
    }
    return capval
}

//go:linkname get_cpu_count runtime.getCPUCount
function get_cpu_count() -> int32 {
    let n = sysconf(SC_NPROCESSORS_ONLN) as int32
    if n < 1 {
        return 1
    }
    {
        let cents = getcpucap() as int32
        if cents > 0 {
            let ncap = (cents + 99) / 100
            if ncap < n {
                return ncap
            }
        }
    }
    return n
}

//go:nosplit
function getrctl(controlname: unsafe::Pointer, oldbuf: unsafe::Pointer, newbuf: unsafe::Pointer, flags: uint32) -> uintptr {
    return sysvicall4(&libc_getrctl, controlname as uintptr, oldbuf as uintptr, newbuf as uintptr, flags as uintptr)
}

//go:nosplit
function rctlblk_get_local_action(buf: unsafe::Pointer) -> uintptr {
    return sysvicall2(&libc_rctlblk_get_local_action, buf as uintptr, 0 as uintptr)
}

//go:nosplit
function rctlblk_get_local_flags(buf: unsafe::Pointer) -> uintptr {
    return sysvicall1(&libc_rctlblk_get_local_flags, buf as uintptr)
}

//go:nosplit
function rctlblk_get_value(buf: unsafe::Pointer) -> uint64 {
    return sysvicall1(&libc_rctlblk_get_value, buf as uintptr) as uint64
}

//go:nosplit
function rctlblk_size() -> uintptr {
    return sysvicall0(&libc_rctlblk_size)
}

//go:cgo_import_dynamic libc_getrctl getrctl "libc.so"
//go:cgo_import_dynamic libc_rctlblk_get_local_action rctlblk_get_local_action "libc.so"
//go:cgo_import_dynamic libc_rctlblk_get_local_flags rctlblk_get_local_flags "libc.so"
//go:cgo_import_dynamic libc_rctlblk_get_value rctlblk_get_value "libc.so"
//go:cgo_import_dynamic libc_rctlblk_size rctlblk_size "libc.so"
//go:linkname libc_getrctl libc_getrctl
//go:linkname libc_rctlblk_get_local_action libc_rctlblk_get_local_action
//go:linkname libc_rctlblk_get_local_flags libc_rctlblk_get_local_flags
//go:linkname libc_rctlblk_get_value libc_rctlblk_get_value
//go:linkname libc_rctlblk_size libc_rctlblk_size

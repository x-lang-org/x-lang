// Copyright 2018 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.
//x:build freebsd && (386 || amd64)

// X 0.0.3 — src/runtime/vdso_freebsd_x86.x
module runtime

import internal.runtime.atomic
import unsafe

const VDSO_TH_ALGO_X86_TSC = 1

const VDSO_TH_ALGO_X86_HPET = 2

const HPET_DEV_MAP_MAX = 10

const HPET_MAIN_COUNTER = 0xf0

const HPET_DEV_PATH = "/dev/hpetX\x00"

//x:linkname hpet_dev_map runtime.hpetDevMap
let mutable hpet_dev_map: [uintptr; HPET_DEV_MAP_MAX]

//x:nosplit
function (th: &VdsoTimehands).get_tsc_timecounter() -> uint32 {
    let mutable tsc = cputicks_inner()
    if th.x86_shift > 0 {
        tsc >>= th.x86_shift
    }
    return tsc as uint32
}

//x:nosplit
function (th: &VdsoTimehands).get_hpet_timecounter() -> (uint32, boolean) {
    let idx = th.x86_hpet_idx as integer
    if idx >= hpet_dev_map.length() {
        return (0, false)
    }
    let mutable p = atomic::loaduintptr(&hpet_dev_map[idx])
    if p == 0 {
        systemstack(function() {
            init_hpet_timecounter(idx)
        })
        p = atomic::loaduintptr(&hpet_dev_map[idx])
    }
    if p == ~(0 as uintptr) {
        return (0, false)
    }
    return (*((p + HPET_MAIN_COUNTER) as unsafe::Pointer as &uint32), true)
}

//x:linkname init_hpet_timecounter runtime.initHPETTimecounter
//x:systemstack
function init_hpet_timecounter(idx: integer) {
    const DIGITS = "0123456789"
    let mutable dev_path: [byte; HPET_DEV_PATH.length()] = ([byte; 11])::zero()
    dev_path[..].copy_from(HPET_DEV_PATH)
    dev_path[9] = DIGITS[idx]
    let fd = open_inner(&dev_path[0], 0 | O_CLOEXEC, 0)
    if fd < 0 {
        atomic::casuintptr(&hpet_dev_map[idx], 0, ~(0 as uintptr))
        return
    }
    let (addr, mmap_err) = mmap_inner(nil, phys_page_size_inner, PROT_READ, MAP_SHARED, fd, 0)
    closefd(fd)
    let mutable new_p = addr as uintptr
    if mmap_err != 0 {
        new_p = ~(0 as uintptr)
    }
    if not atomic::casuintptr(&hpet_dev_map[idx], 0, new_p) and mmap_err == 0 {
        munmap_inner(addr, phys_page_size_inner)
    }
}

//x:nosplit
function (mutable th: &VdsoTimehands).get_timecounter() -> (uint32, boolean) {
    when th.algo is {
        VDSO_TH_ALGO_X86_TSC => {
            return (th.get_tsc_timecounter(), true)
        }
        VDSO_TH_ALGO_X86_HPET => {
            return th.get_hpet_timecounter()
        }
        _ => {
            return (0, false)
        }
    }
}

// Copyright 2018 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.
//go:build freebsd

// Translated from go1.27.5 src/runtime/vdso_freebsd.go
module runtime

import internal.runtime.atomic
import unsafe

const VDSO_TH_NUM = 4

//go:linkname timekeep_shared_page runtime.timekeepSharedPage
let mutable timekeep_shared_page: &VdsoTimekeep

//go:nosplit
export function (mutable bt: &Bintime).add(bt2: &Bintime) {
    let u = bt.frac
    bt.frac += bt2.frac
    if u > bt.frac {
        bt.sec += 1
    }
    bt.sec += bt2.sec
}

//go:nosplit
export function (mutable bt: &Bintime).add_x(x: uint64) {
    let u = bt.frac
    bt.frac += x
    if u > bt.frac {
        bt.sec += 1
    }
}

//go:linkname binuptime_dummy runtime.binuptimeDummy
// binuptime_dummy is used in binuptime as the address of an atomic.Load, to simulate
// an atomic_thread_fence_acq() call which behaves as an instruction reordering and
// memory barrier.
let mutable binuptime_dummy: uint32

//go:linkname zero_bintime runtime.zeroBintime
let mutable zero_bintime: Bintime

// based on /usr/src/lib/libc/sys/__vdso_gettimeofday.c
//go:nosplit
function binuptime(abs: boolean) -> Bintime {
    let mutable bt = Bintime {}
    let mutable timehands = add(timekeep_shared_page as unsafe::Pointer, VDSO_TIMEKEEP_SIZE) as &[VdsoTimehands; VDSO_TH_NUM]
    loop {
        if timekeep_shared_page.enabled == 0 {
            return zero_bintime
        }
        let curr = atomic::load(&timekeep_shared_page.current)
        if curr >= timehands.length() as uint32 {
            return zero_bintime
        }
        let mutable th = &timehands[curr]
        let gen = atomic::load(&th.gen)
        bt = th.offset
        {
            let (tc, ok) = th.get_timecounter()
            if not ok {
                return zero_bintime
            } else {
                let delta = (tc - th.offset_count) & th.counter_mask
                bt.add_x(th.scale * (delta as uint64))
            }
        }
        if abs {
            bt.add(&th.boottime)
        }
        atomic::load(&binuptime_dummy)
        if curr == timekeep_shared_page.current and gen != 0 and gen == th.gen {
            break
        }
    }
    return bt
}

//go:linkname vdso_clock_gettime runtime.vdsoClockGettime
//go:nosplit
function vdso_clock_gettime(clock_id: int32) -> Bintime {
    if timekeep_shared_page == nil or timekeep_shared_page.ver != VDSO_TK_VER_CURR {
        return zero_bintime
    }
    let mutable abs = false
    when clock_id is {
        CLOCK_MONOTONIC => {
        }
        CLOCK_REALTIME => {
            abs = true
        }
        _ => {
            return zero_bintime
        }
    }
    return binuptime(abs)
}

extern function fallback_nanotime() -> int64

extern function fallback_walltime() -> (int64, int32)

//go:nosplit
function nanotime1() -> int64 {
    let bt = vdso_clock_gettime(CLOCK_MONOTONIC)
    if bt == zero_bintime {
        return fallback_nanotime()
    }
    return (1e9 * (bt.sec as uint64) + ((1e9 * ((bt.frac >> 32) as uint64)) >> 32)) as int64
}

function walltime() -> (int64, int32) {
    let bt = vdso_clock_gettime(CLOCK_REALTIME)
    if bt == zero_bintime {
        return fallback_walltime()
    }
    return (bt.sec as int64, ((1e9 * ((bt.frac >> 32) as uint64)) >> 32) as int32)
}

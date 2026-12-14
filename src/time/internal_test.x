// Copyright 2011 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// Translated from go1.27.5 src/time/internal_test.go
module time

import unsafe as _

function init() {
    force_us_pacific_for_testing()
}

//go:linkname init_testing_zone time.initTestingZone
function init_testing_zone() {
    let sources = ["../../lib/time/zoneinfo.zip"]
    let (mutable z, err) = load_location_inner("America/Los_Angeles", sources)
    if err != nil {
        panic("cannot load America/Los_Angeles for testing: " + err.error() + "; you may want to use -tags=timetzdata")
    }
    z.name = "Local"
    local_loc = *z
}

//go:linkname orig_platform_zone_sources time.origPlatformZoneSources
let orig_platform_zone_sources: [string] = platform_zone_sources

//go:linkname disable_platform_sources_inner time.disablePlatformSources
function disable_platform_sources_inner() -> () -> unit {
    platform_zone_sources = nil
    return function() {
        platform_zone_sources = orig_platform_zone_sources
    }
}

//go:linkname interrupt time.Interrupt
export let interrupt = interrupt_inner

//go:linkname days_in time.DaysIn
export let days_in = days_in_inner

function empty(arg: any, seq: uintptr, delta: int64) {
}

//go:linkname check_runtime_timer_period_overflow time.CheckRuntimeTimerPeriodOverflow
// Test that a runtimeTimer with a period that would overflow when on
// expiration does not throw or cause other timers to hang.
// This test has to be in internal_test.go since it fiddles with
// unexported data structures.
export function check_runtime_timer_period_overflow() {
    let mutable t = new_timer_inner(runtime_nano(), (1 << 63) - 1, empty, nil, nil)
    defer t.stop()
    after(25 * MILLISECOND).receive()
}

//go:linkname min_mono_time time.MinMonoTime
export let min_mono_time = Time { wall: 1 << 63, ext: -1 << 63, loc: utc }

//go:linkname max_mono_time time.MaxMonoTime
export let max_mono_time = Time { wall: 1 << 63, ext: (1 << 63) - 1, loc: utc }

//go:linkname not_mono_negative_time time.NotMonoNegativeTime
export let not_mono_negative_time = Time { wall: 0, ext: (-1 << 63) + 50 }

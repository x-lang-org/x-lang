// Copyright 2011 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// Translated from go1.27.5 src/time/internal_test.go
module time

function init() {
    force_us_pacific_for_testing()
}

function init_testing_zone() {
    let sources = ["../../lib/time/zoneinfo.zip"]
    let (mutable z, err) = load_location_inner("America/Los_Angeles", sources)
    if err != nil {
        panic("cannot load America/Los_Angeles for testing: " + err.error() + "; you may want to use -tags=timetzdata")
    }
    z.name = "Local"
    local_loc = *z
}

let orig_platform_zone_sources: [string] = platform_zone_sources

function disable_platform_sources_inner() -> () -> unit {
    platform_zone_sources = nil
    return function() {
        platform_zone_sources = orig_platform_zone_sources
    }
}

export let interrupt = interrupt_inner

export let days_in = days_in_inner

function empty(arg: any, seq: uintptr, delta: int64) {
}

// Test that a runtimeTimer with a period that would overflow when on
// expiration does not throw or cause other timers to hang.
// This test has to be in internal_test.go since it fiddles with
// unexported data structures.
export function check_runtime_timer_period_overflow() {
    let mutable t = new_timer_inner(runtime_nano(), (1 << 63) - 1, empty, nil, nil)
    defer t.stop()
    after(25 * MILLISECOND).receive()
}

export let min_mono_time = Time { wall: 1 << 63, ext: -1 << 63, loc: utc }

export let max_mono_time = Time { wall: 1 << 63, ext: (1 << 63) - 1, loc: utc }

export let not_mono_negative_time = Time { wall: 0, ext: (-1 << 63) + 50 }

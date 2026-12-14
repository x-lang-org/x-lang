// run
// Copyright 2009 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.
// Test heap sampling logic.

// X 0.0.1 — test/heapsampling.x
module main

import fmt
import math
import runtime

let mutable a16: &[byte; 16]

let mutable a512: &[byte; 512]

let mutable a256: &[byte; 256]

let mutable a1k: &[byte; 1024]

let mutable a16k: &[byte; 16 * 1024]

let mutable a17k: &[byte; 17 * 1024]

let mutable a18k: &[byte; 18 * 1024]

// This test checks that heap sampling produces reasonable results.
// Note that heap sampling uses randomization, so the results vary for
// run to run. To avoid flakes, this test performs multiple
// experiments and only complains if all of them consistently fail.
function main() {
    runtime::mem_profile_rate = 16 * 1024
    {
        let err = test_interleaved_allocations()
        if err != nil {
            panic(err.error())
        }
    }
    {
        let err = test_small_allocations()
        if err != nil {
            panic(err.error())
        }
    }
}

// Repeatedly exercise a set of allocations and check that the heap
// profile collected by the runtime unsamples to a reasonable
// value. Because sampling is based on randomization, there can be
// significant variability on the unsampled data. To account for that,
// the testcase allows for a 10% margin of error, but only fails if it
// consistently fails across three experiments, avoiding flakes.
function test_interleaved_allocations() -> Error {
    const ITERS = 50000
    let frames = ["main.allocInterleaved1", "main.allocInterleaved2", "main.allocInterleaved3"]
    let leaf_frame = "main.allocInterleaved"
    alloc_interleaved1(ITERS)
    if check_allocations(get_mem_profile_records(), leaf_frame, frames[0..<1], ITERS, alloc_interleaved_sizes) == nil {
        return nil
    }
    alloc_interleaved2(ITERS)
    if check_allocations(get_mem_profile_records(), leaf_frame, frames[0..<2], ITERS, alloc_interleaved_sizes) == nil {
        return nil
    }
    alloc_interleaved3(ITERS)
    return check_allocations(get_mem_profile_records(), leaf_frame, frames[0..<3], ITERS, alloc_interleaved_sizes)
}

let alloc_interleaved_sizes: [int64] = [17 * 1024, 1024, 18 * 1024, 512, 16 * 1024, 256]

// alloc_interleaved stress-tests the heap sampling logic by interleaving large and small allocations.
function alloc_interleaved(n: integer) {
    {
        let mutable i = 0
        while i < n {
            a17k = &([byte; 17 * 1024])::zero()
            a1k = &([byte; 1024])::zero()
            a18k = &([byte; 18 * 1024])::zero()
            a512 = &([byte; 512])::zero()
            a16k = &([byte; 16 * 1024])::zero()
            a256 = &([byte; 256])::zero()
            runtime::gosched()
            i += 1
        }
    }
}

function alloc_interleaved1(n: integer) {
    alloc_interleaved(n)
}

function alloc_interleaved2(n: integer) {
    alloc_interleaved(n)
}

function alloc_interleaved3(n: integer) {
    alloc_interleaved(n)
}

// Repeatedly exercise a set of allocations and check that the heap
// profile collected by the runtime unsamples to a reasonable
// value. Because sampling is based on randomization, there can be
// significant variability on the unsampled data. To account for that,
// the testcase allows for a 10% margin of error, but only fails if it
// consistently fails across three experiments, avoiding flakes.
function test_small_allocations() -> Error {
    const ITERS = 50000
    let sizes: [int64] = [1024, 512, 256]
    let frames = ["main.allocSmall1", "main.allocSmall2", "main.allocSmall3"]
    let leaf_frame = "main.allocSmall"
    alloc_small1(ITERS)
    if check_allocations(get_mem_profile_records(), leaf_frame, frames[0..<1], ITERS, sizes) == nil {
        return nil
    }
    alloc_small2(ITERS)
    if check_allocations(get_mem_profile_records(), leaf_frame, frames[0..<2], ITERS, sizes) == nil {
        return nil
    }
    alloc_small3(ITERS)
    return check_allocations(get_mem_profile_records(), leaf_frame, frames[0..<3], ITERS, sizes)
}

// alloc_small performs only small allocations for sanity testing.
function alloc_small(n: integer) {
    {
        let mutable i = 0
        while i < n {
            a1k = &([byte; 1024])::zero()
            a512 = &([byte; 512])::zero()
            a256 = &([byte; 256])::zero()
            runtime::gosched()
            i += 1
        }
    }
}

// Three separate instances of testing to avoid flakes. Will report an error
// only if they all consistently report failures.
function alloc_small1(n: integer) {
    alloc_small(n)
}

function alloc_small2(n: integer) {
    alloc_small(n)
}

function alloc_small3(n: integer) {
    alloc_small(n)
}

// check_allocations validates that the profile records collected for
// the named function are consistent with count contiguous allocations
// of the specified sizes.
// Check multiple functions and only report consistent failures across
// multiple tests.
// Look only at samples that include the named frames, and group the
// allocations by their line number. All these allocations are done from
// the same leaf function, so their line numbers are the same.
function check_allocations(records: [runtime::MemProfileRecord], leaf_frame: string, frames: [string], count: int64, size: [int64]) -> Error {
    let mutable objects_per_line = ({integer: [int64]})::new()
    let mutable bytes_per_line = ({integer: [int64]})::new()
    let mutable total_count: [int64] = []
    let mutable first_line: integer = 0
    for ln in alloc_objects(records, leaf_frame, frames[0]).keys() {
        if first_line == 0 or first_line > ln {
            first_line = ln
        }
    }
    for frame in frames {
        let mutable object_count: int64 = 0
        let a = alloc_objects(records, leaf_frame, frame)
        for s in 0..<size.length() {
            let ln = first_line + s
            objects_per_line[ln] = objects_per_line[ln].appending(a[ln].objects)
            bytes_per_line[ln] = bytes_per_line[ln].appending(a[ln].bytes)
            object_count += a[ln].objects
        }
        total_count = total_count.appending(object_count)
    }
    for (i, w) in size {
        let ln = first_line + i
        {
            let err = check_value(frames[0], ln, "objects", count, objects_per_line[ln])
            if err != nil {
                return err
            }
        }
        {
            let err = check_value(frames[0], ln, "bytes", count * w, bytes_per_line[ln])
            if err != nil {
                return err
            }
        }
    }
    return check_value(frames[0], 0, "total", count * (size.length() as int64), total_count)
}

// check_value checks an unsampled value against its expected value.
// Given that this is a sampled value, it will be unexact and will change
// from run to run. Only report it as a failure if all the values land
// consistently far from the expected value.
function check_value(fname: string, ln: integer, test_name: string, want: int64, got: [int64]) -> Error {
    if got == nil {
        return fmt::errorf("unexpected empty result")
    }
    let mutable min = got[0]
    let mutable max = got[0]
    for g in got[1..] {
        if g < min {
            min = g
        }
        if g > max {
            max = g
        }
    }
    let margin = want / 10
    if min > want + margin or max < want - margin {
        return fmt::errorf("%s:%d want %s in [%d: %d], got %v", fname, ln, test_name, want - margin, want + margin, got)
    }
    return nil
}

function get_mem_profile_records() -> [runtime::MemProfileRecord] {
    runtime::gc()
    runtime::gc()
    let mutable p: [runtime::MemProfileRecord] = nil
    let (mutable n, mutable ok) = runtime::mem_profile(nil, true)
    loop {
        p = ([runtime::MemProfileRecord])::with_length(n + 50)
        (n, ok) = runtime::mem_profile(p, true)
        if ok {
            p = p[0..<n]
            break
        }
    }
    return p
}

struct AllocStat {
    bytes: int64,
    objects: int64,
}

// alloc_objects examines the profile records for samples including the
// named function and returns the allocation stats aggregated by
// source line number of the allocation (at the leaf frame).
function alloc_objects(records: [runtime::MemProfileRecord], leaf_frame: string, func_val: string) -> {integer: AllocStat} {
    let mutable a = ({integer: AllocStat})::new()
    for r in records {
        let mutable pcs: [uintptr] = nil
        for s in r.stack0 {
            if s == 0 {
                break
            }
            pcs = pcs.appending(s)
        }
        let mutable frames = runtime::callers_frames(pcs)
        let mutable line = 0
        loop {
            let (frame, more) = frames.next()
            let name = frame.function
            if name == leaf_frame and line == 0 {
                line = frame.line
            }
            if name == func_val {
                let mutable alloc_stat = a[line]
                alloc_stat.bytes += r.alloc_bytes
                alloc_stat.objects += r.alloc_objects
                a[line] = alloc_stat
            }
            if not more {
                break
            }
        }
    }
    for (line, stats) in a {
        let (objects, bytes) = scale_heap_sample(stats.objects, stats.bytes, runtime::mem_profile_rate as int64)
        a[line] = AllocStat { bytes: bytes, objects: objects }
    }
    return a
}

// scale_heap_sample unsamples heap allocations.
// Taken from src/cmd/pprof/internal/profile/legacy_profile.go
function scale_heap_sample(count: int64, size: int64, rate: int64) -> (int64, int64) {
    if count == 0 or size == 0 {
        return (0, 0)
    }
    if rate <= 1 {
        return (count, size)
    }
    let avg_size = (size as float) / (count as float)
    let scale = 1 / (1 - math::exp(-avg_size / (rate as float)))
    return (((count as float) * scale) as int64, ((size as float) * scale) as int64)
}

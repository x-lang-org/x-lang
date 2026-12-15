// Copyright 2016 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// X 0.0.1 — src/runtime/pprof/protomem_test.x
module pprof

import bytes
import fmt
import internal.asan
import internal.profile
import internal.profilerecord
import internal.testenv
import runtime
import slices
import strings
import testing
import unsafe as _

//x:linkname test_convert_mem_profile runtime/pprof.TestConvertMemProfile
export function test_convert_mem_profile(mutable t: &testing::T) {
    let (addr1, addr2, map1, map2) = test_p_cs(t)
    let a1 = (addr1 as uintptr) + 1
    let a2 = (addr2 as uintptr) + 1
    let rate = (512 * 1024) as int64
    let rec: [profilerecord::MemProfileRecord] = [profilerecord::MemProfileRecord { object_size: 1024, alloc_objects: 4, free_objects: 1, stack: [a1, a2] }, profilerecord::MemProfileRecord { object_size: 512 * 1024, alloc_objects: 1, free_objects: 0, stack: [a2 + 1, a2 + 2] }, profilerecord::MemProfileRecord {
        object_size: 512 * 1024,
        alloc_objects: 1,
        free_objects: 1,
        stack: [a1 + 1, a1 + 2, a2 + 3],
    }]
    let period_type = &profile::ValueType { type: "space", unit: "bytes" }
    let sample_type: [&profile::ValueType] = [&profile::ValueType { type: "alloc_objects", unit: "count" }, &profile::ValueType { type: "alloc_space", unit: "bytes" }, &profile::ValueType { type: "inuse_objects", unit: "count" }, &profile::ValueType { type: "inuse_space", unit: "bytes" }]
    let samples: [&profile::Sample] = [&profile::Sample { value: [2050, 2099200, 1537, 1574400], location: [&profile::Location { id: 1, mapping: map1, address: addr1 }, &profile::Location { id: 2, mapping: map2, address: addr2 }], num_label: { "bytes": [1024] } }, &profile::Sample { value: [1, 829411, 1, 829411], location: [&profile::Location { id: 3, mapping: map2, address: addr2 + 1 }, &profile::Location { id: 4, mapping: map2, address: addr2 + 2 }], num_label: { "bytes": [512 * 1024] } }, &profile::Sample { value: [1, 829411, 0, 0], location: [&profile::Location { id: 5, mapping: map1, address: addr1 + 1 }, &profile::Location { id: 6, mapping: map1, address: addr1 + 2 }, &profile::Location { id: 7, mapping: map2, address: addr2 + 3 }], num_label: { "bytes": [512 * 1024] } }]
    for tc in (([struct { name: string, default_sample_type: string }]) { struct { name: string, default_sample_type: string } { name: "heap", default_sample_type: "" }, struct { name: string, default_sample_type: string } { name: "allocs", default_sample_type: "alloc_space" } }) {
        t.run(tc.name, function(mutable t: &testing::T) {
            let mutable buf = bytes::Buffer {}
            {
                let err = write_heap_proto(&buf, rec, rate, tc.default_sample_type)
                if err != nil {
                    t.fatalf("writing profile: %v", err)
                }
            }
            let (p, err) = profile::parse(&buf)
            if err != nil {
                t.fatalf("profile.Parse: %v", err)
            }
            check_profile(t, p, rate, period_type, sample_type, samples, tc.default_sample_type)
        })
    }
}

function generic_alloc_func<T: uint32 | uint64>(n: integer) -> [T] {
    return ([T])::with_length(n)
}

//x:linkname profile_to_strings runtime/pprof.profileToStrings
function profile_to_strings(p: &profile::Profile) -> [string] {
    let mutable res: [string] = nil
    for s in p.sample {
        res = res.appending(sample_to_string(s))
    }
    return res
}

//x:linkname sample_to_string runtime/pprof.sampleToString
function sample_to_string(s: &profile::Sample) -> string {
    let mutable funcs: [string] = nil
    {
        let mutable i = s.location.length() - 1
        while i >= 0 {
            let loc = s.location[i]
            funcs = location_to_strings(loc, funcs)
            i -= 1
        }
    }
    return fmt::sprintf("%s %v", strings::join(funcs, ";"), s.value)
}

//x:linkname location_to_strings runtime/pprof.locationToStrings
function location_to_strings(loc: &profile::Location, mutable funcs: [string]) -> [string] {
    for j in 0..<loc.line.length() {
        let line = loc.line[loc.line.length() - 1 - j]
        funcs = funcs.appending(line.function.name)
    }
    return funcs
}

//x:linkname test_generics_hash_key_in_pprof_builder runtime/pprof.TestGenericsHashKeyInPprofBuilder
// This is a regression test for https://go.dev/issue/64528.
export function test_generics_hash_key_in_pprof_builder(mutable t: &testing::T) {
    if asan::ENABLED {
        t.skip("extra allocations with -asan throw off the test; see #70079")
    }
    let previous_rate = runtime::mem_profile_rate
    runtime::mem_profile_rate = 1
    defer function() {
        runtime::mem_profile_rate = previous_rate
    }()
    for sz in (([integer]) { 128, 256 }) {
        generic_alloc_func<uint32>(sz / 4)
    }
    for sz in (([integer]) { 64, 128 }) {
        generic_alloc_func<uint64>(sz / 8)
    }
    runtime::gc()
    let buf = bytes::new_buffer(nil)
    {
        let err = write_heap_profile(buf)
        if err != nil {
            t.fatalf("writing profile: %v", err)
        }
    }
    let (p, err) = profile::parse(buf)
    if err != nil {
        t.fatalf("profile.Parse: %v", err)
    }
    let actual = profile_to_strings(p)
    let expected = ["testing.tRunner;runtime/pprof.TestGenericsHashKeyInPprofBuilder;runtime/pprof.generic_alloc_func[go.shape.uint32] [1 128 0 0]", "testing.tRunner;runtime/pprof.TestGenericsHashKeyInPprofBuilder;runtime/pprof.generic_alloc_func[go.shape.uint32] [1 256 0 0]", "testing.tRunner;runtime/pprof.TestGenericsHashKeyInPprofBuilder;runtime/pprof.generic_alloc_func[go.shape.uint64] [1 64 0 0]", "testing.tRunner;runtime/pprof.TestGenericsHashKeyInPprofBuilder;runtime/pprof.generic_alloc_func[go.shape.uint64] [1 128 0 0]"]
    for l in expected {
        if not slices::contains(actual, l) {
            t.errorf("profile = %v\nwant = %v", strings::join(actual, "\n"), l)
        }
    }
}

struct OpAlloc {
    buf: [byte; 128],
}

struct OpCall {}

let mutable sink: [byte]

//x:linkname store_alloc runtime/pprof.storeAlloc
function store_alloc() {
    sink = ([byte])::with_length(16)
}

function non_recursive_generic_alloc_function<CurrentOp, OtherOp>(alloc: boolean) {
    if alloc {
        store_alloc()
    } else {
        non_recursive_generic_alloc_function<OtherOp, CurrentOp>(true)
    }
}

//x:linkname test_generics_inline_locations runtime/pprof.TestGenericsInlineLocations
export function test_generics_inline_locations(mutable t: &testing::T) {
    if asan::ENABLED {
        t.skip("extra allocations with -asan throw off the test; see #70079")
    }
    if testenv::optimization_off() {
        t.skip("skipping test with optimizations disabled")
    }
    let previous_rate = runtime::mem_profile_rate
    runtime::mem_profile_rate = 1
    defer function() {
        runtime::mem_profile_rate = previous_rate
        sink = nil
    }()
    non_recursive_generic_alloc_function<OpAlloc, OpCall>(true)
    non_recursive_generic_alloc_function<OpCall, OpAlloc>(false)
    runtime::gc()
    let buf = bytes::new_buffer(nil)
    {
        let err = write_heap_profile(buf)
        if err != nil {
            t.fatalf("writing profile: %v", err)
        }
    }
    let (p, err) = profile::parse(buf)
    if err != nil {
        t.fatalf("profile.Parse: %v", err)
    }
    const EXPECTED_SAMPLE = "testing.tRunner;runtime/pprof.TestGenericsInlineLocations;runtime/pprof.non_recursive_generic_alloc_function[go.shape.struct {},go.shape.struct { runtime/pprof.buf [128]uint8 }];runtime/pprof.non_recursive_generic_alloc_function[go.shape.struct { runtime/pprof.buf [128]uint8 },go.shape.struct {}];runtime/pprof.storeAlloc [1 16 1 16]"
    const EXPECTED_LOCATION = "runtime/pprof.non_recursive_generic_alloc_function[go.shape.struct {},go.shape.struct { runtime/pprof.buf [128]uint8 }];runtime/pprof.non_recursive_generic_alloc_function[go.shape.struct { runtime/pprof.buf [128]uint8 },go.shape.struct {}];runtime/pprof.storeAlloc"
    const EXPECTED_LOCATION_NEW_INLINER = "runtime/pprof.TestGenericsInlineLocations;" + EXPECTED_LOCATION
    let mutable s: &profile::Sample = nil
    for sample in p.sample {
        if sample_to_string(sample) == EXPECTED_SAMPLE {
            s = sample
            break
        }
    }
    if s == nil {
        t.fatalf("expected \n%s\ngot\n%s", EXPECTED_SAMPLE, strings::join(profile_to_strings(p), "\n"))
    }
    let loc = s.location[0]
    let actual = strings::join(location_to_strings(loc, nil), ";")
    if EXPECTED_LOCATION != actual and EXPECTED_LOCATION_NEW_INLINER != actual {
        t.errorf("expected a location with at least 3 functions\n%s\ngot\n%s\n", EXPECTED_LOCATION, actual)
    }
}

//x:linkname grow_map runtime/pprof.growMap
function grow_map() {
    let mutable m = ({integer: integer})::new()
    for i in 0..<512 {
        m[i] = i
    }
}

//x:linkname test_heap_runtime_frames runtime/pprof.TestHeapRuntimeFrames
// Runtime frames are hidden in heap profiles.
// This is a regression test for https://go.dev/issue/71174.
export function test_heap_runtime_frames(mutable t: &testing::T) {
    let previous_rate = runtime::mem_profile_rate
    runtime::mem_profile_rate = 1
    defer function() {
        runtime::mem_profile_rate = previous_rate
    }()
    grow_map()
    runtime::gc()
    let buf = bytes::new_buffer(nil)
    {
        let err = write_heap_profile(buf)
        if err != nil {
            t.fatalf("writing profile: %v", err)
        }
    }
    let (p, err) = profile::parse(buf)
    if err != nil {
        t.fatalf("profile.Parse: %v", err)
    }
    let actual = profile_to_strings(p)
    let mutable found_grow_map = false
    for l in actual {
        if not strings::contains(l, "runtime/pprof.growMap") {
            continue
        }
        found_grow_map = true
        if strings::contains(l, "runtime.") {
            t.errorf("Sample got %s, want no runtime frames", l)
        }
        if strings::contains(l, "internal/runtime/") {
            t.errorf("Sample got %s, want no runtime frames", l)
        }
        if strings::contains(l, "mapassign") {
            t.errorf("Sample got %s, want no mapassign frames", l)
        }
    }
    if not found_grow_map {
        t.errorf("Profile got:\n%s\nwant sample in runtime/pprof.growMap", strings::join(actual, "\n"))
    }
}

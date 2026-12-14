// Copyright 2016 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// Translated from go1.27.5 src/sync/map_test.go
module sync_test

import internal.sync as isync
import internal.testenv
import math.rand
import reflect
import runtime
import sync
import sync.atomic
import testing
import testing.quick
import unsafe as _

type MapOp = string

const OP_LOAD = "Load" as MapOp

const OP_STORE = "Store" as MapOp

const OP_LOAD_OR_STORE = "LoadOrStore" as MapOp

const OP_LOAD_AND_DELETE = "LoadAndDelete" as MapOp

const OP_DELETE = "Delete" as MapOp

const OP_SWAP = "Swap" as MapOp

const OP_COMPARE_AND_SWAP = "CompareAndSwap" as MapOp

const OP_COMPARE_AND_DELETE = "CompareAndDelete" as MapOp

const OP_CLEAR = "Clear" as MapOp

//go:linkname map_ops sync.mapOps
let map_ops = ([MapOp; 9]) { OP_LOAD, OP_STORE, OP_LOAD_OR_STORE, OP_LOAD_AND_DELETE, OP_DELETE, OP_SWAP, OP_COMPARE_AND_SWAP, OP_COMPARE_AND_DELETE, OP_CLEAR }

// MapCall is a quick.Generator for calls on mapInterface.
struct MapCall {
    op: MapOp,
    k: any,
    v: any,
}

function (c: MapCall).apply(m: MapInterface) -> (any, boolean) {
    when c.op is {
        OP_LOAD => {
            return m.load(c.k)
        }
        OP_STORE => {
            m.store(c.k, c.v)
            return (nil, false)
        }
        OP_LOAD_OR_STORE => {
            return m.load_or_store(c.k, c.v)
        }
        OP_LOAD_AND_DELETE => {
            return m.load_and_delete(c.k)
        }
        OP_DELETE => {
            m.delete(c.k)
            return (nil, false)
        }
        OP_SWAP => {
            return m.swap(c.k, c.v)
        }
        OP_COMPARE_AND_SWAP => {
            if m.compare_and_swap(c.k, c.v, rand::int_val()) {
                m.delete(c.k)
                return (c.v, true)
            }
            return (nil, false)
        }
        OP_COMPARE_AND_DELETE => {
            if m.compare_and_delete(c.k, c.v) {
                {
                    let (_, ok) = m.load(c.k)
                    if not ok {
                        return (nil, true)
                    }
                }
            }
            return (nil, false)
        }
        OP_CLEAR => {
            m.clear()
            return (nil, false)
        }
        _ => {
            panic("invalid mapOp")
        }
    }
}

struct MapResult {
    value: any,
    ok: boolean,
}

//go:linkname rand_value sync.randValue
function rand_value(mutable r: &rand::Rand) -> any {
    let mutable b = ([byte])::with_length(r.intn(4))
    for i in 0..<b.length() {
        b[i] = 'a' + (rand::intn(26) as byte)
    }
    return b as string
}

export function (MapCall).generate(r: &rand::Rand, size: integer) -> reflect::Value {
    let mutable c = MapCall { op: map_ops[rand::intn(map_ops.length())], k: rand_value(r) }
    when c.op is {
        OP_STORE | OP_LOAD_OR_STORE => {
            c.v = rand_value(r)
        }
    }
    return reflect::value_of(c)
}

//go:linkname apply_calls sync.applyCalls
function apply_calls(m: MapInterface, calls: [MapCall]) -> ([MapResult], {any: any}) {
    let mutable results: [MapResult] = nil
    let mutable final: {any: any} = nil
    for c in calls {
        let (v, ok) = c.apply(m)
        results = results.appending(MapResult { value: v, ok: ok })
    }
    final = ({any: any})::new()
    m.range(function(k: any, v: any) -> boolean {
        final[k] = v
        return true
    })
    return (results, final)
}

//go:linkname apply_map sync.applyMap
function apply_map(calls: [MapCall]) -> ([MapResult], {any: any}) {
    return apply_calls(&sync::Map {}, calls)
}

//go:linkname apply_rw_mutex_map sync.applyRWMutexMap
function apply_rw_mutex_map(calls: [MapCall]) -> ([MapResult], {any: any}) {
    return apply_calls(&RWMutexMap {}, calls)
}

//go:linkname apply_deep_copy_map sync.applyDeepCopyMap
function apply_deep_copy_map(calls: [MapCall]) -> ([MapResult], {any: any}) {
    return apply_calls(&DeepCopyMap {}, calls)
}

//go:linkname apply_hash_trie_map sync.applyHashTrieMap
function apply_hash_trie_map(calls: [MapCall]) -> ([MapResult], {any: any}) {
    return apply_calls(&isync::HashTrieMap<any, any> {}, calls)
}

//go:linkname test_map_matches_rw_mutex sync.TestMapMatchesRWMutex
export function test_map_matches_rw_mutex(mutable t: &testing::T) {
    {
        let err = quick::check_equal(apply_map, apply_rw_mutex_map, nil)
        if err != nil {
            t.error(err)
        }
    }
}

//go:linkname test_map_matches_deep_copy sync.TestMapMatchesDeepCopy
export function test_map_matches_deep_copy(mutable t: &testing::T) {
    {
        let err = quick::check_equal(apply_map, apply_deep_copy_map, nil)
        if err != nil {
            t.error(err)
        }
    }
}

//go:linkname test_map_matches_hash_trie_map sync.TestMapMatchesHashTrieMap
export function test_map_matches_hash_trie_map(mutable t: &testing::T) {
    {
        let err = quick::check_equal(apply_map, apply_hash_trie_map, nil)
        if err != nil {
            t.error(err)
        }
    }
}

//go:linkname test_concurrent_range sync.TestConcurrentRange
export function test_concurrent_range(mutable t: &testing::T) {
    const MAP_SIZE = 1 << 10
    let mutable m = &sync::Map {}
    {
        let mutable n = 1 as int64
        while n <= MAP_SIZE {
            m.store(n, n)
            n += 1
        }
    }
    let done = Channel<struct {}>::new()
    let mutable wg = sync::WaitGroup {}
    defer function() {
        done.close()
        wg.wait()
    }()
    {
        let mutable g = runtime::gomaxprocs(0) as int64
        while g > 0 {
            let mutable r = rand::new(rand::new_source(g))
            wg.add(1)
            concurrently { function(g: int64) {
                defer wg.done()
                {
                    let mutable i = 0 as int64
                    loop {
                        wait race {
                            done.receive() => {
                                return
                            }
                            _ => {
                            }
                        }
                        {
                            let mutable n = 1 as int64
                            while n < MAP_SIZE {
                                if r.int63n(MAP_SIZE) == 0 {
                                    m.store(n, n * i * g)
                                } else {
                                    m.load(n)
                                }
                                n += 1
                            }
                        }
                        i += 1
                    }
                }
            }(g) }
            g -= 1
        }
    }
    let mutable iters = 1 << 10
    if testing::short() {
        iters = 16
    }
    {
        let mutable n = iters
        while n > 0 {
            let mutable seen = ({int64: boolean})::with_capacity(MAP_SIZE)
            m.range(function(ki: any, vi: any) -> boolean {
                let k = assert_as<int64>(ki)
                let v = assert_as<int64>(vi)
                if v % k != 0 {
                    t.fatalf("while Storing multiples of %v, Range saw value %v", k, v)
                }
                if seen[k] {
                    t.fatalf("Range visited key %v twice", k)
                }
                seen[k] = true
                return true
            })
            if seen.length() != MAP_SIZE {
                t.fatalf("Range visited %v elements of %v-element Map", seen.length(), MAP_SIZE)
            }
            n -= 1
        }
    }
}

//go:linkname test_issue40999 sync.TestIssue40999
export function test_issue40999(t: &testing::T) {
    let mutable m = sync::Map {}
    m.store(nil, struct {})
    let mutable cleaned_up: uint32 = 0
    while atomic::load_uint32(&cleaned_up) == 0 {
        let p = &integer::zero()
        runtime::add_cleanup(p, function(c: &uint32) {
            atomic::add_uint32(c, 1)
        }, &cleaned_up)
        m.store(p, struct {})
        m.delete(p)
        runtime::gc()
    }
}

//go:linkname test_map_range_nested_call sync.TestMapRangeNestedCall
export function test_map_range_nested_call(mutable t: &testing::T) {
    let mutable m = sync::Map {}
    for (i, v) in ([string; 3]) { "hello", "world", "Go" } {
        m.store(i, v)
    }
    m.range(function(key: any, value: any) -> boolean {
        m.range(function(key: any, value: any) -> boolean {
            {
                let (v, ok) = m.load(key)
                if not ok or not reflect::deep_equal(v, value) {
                    t.fatalf("Nested Range loads unexpected value, got %+v want %+v", v, value)
                }
            }
            {
                let (_, loaded) = m.load_or_store(42, "dummy")
                if loaded {
                    t.fatalf("Nested Range loads unexpected value, want store a new value")
                }
            }
            let val = "sync.Map"
            m.store(42, val)
            {
                let (v, loaded) = m.load_and_delete(42)
                if not loaded or not reflect::deep_equal(v, val) {
                    t.fatalf("Nested Range loads unexpected value, got %v, want %v", v, val)
                }
            }
            return true
        })
        m.delete(key)
        return true
    })
    let mutable length = 0
    m.range(function(key: any, value: any) -> boolean {
        length += 1
        return true
    })
    if length != 0 {
        t.fatalf("Unexpected sync.Map size, got %v want %v", length, 0)
    }
}

//go:linkname test_compare_and_swap_non_existing_key sync.TestCompareAndSwap_NonExistingKey
export function test_compare_and_swap_non_existing_key(mutable t: &testing::T) {
    let mutable m = &sync::Map {}
    if m.compare_and_swap(m, nil, 42) {
        t.fatalf("CompareAndSwap on a non-existing key succeeded")
    }
}

//go:linkname test_map_range_no_allocations sync.TestMapRangeNoAllocations
export function test_map_range_no_allocations(mutable t: &testing::T) {
    testenv::skip_if_optimization_off(t)
    let mutable m = sync::Map {}
    let allocs = testing::allocs_per_run(10, function() {
        m.range(function(key: any, value: any) -> boolean {
            return true
        })
    })
    if allocs > 0 {
        t.errorf("AllocsPerRun of m.Range = %v; want 0", allocs)
    }
}

//go:linkname test_concurrent_clear sync.TestConcurrentClear
// test_concurrent_clear tests concurrent behavior of sync.Map properties to ensure no data races.
// Checks for proper synchronization between Clear, Store, Load operations.
export function test_concurrent_clear(mutable t: &testing::T) {
    let mutable m = sync::Map {}
    let mutable wg = sync::WaitGroup {}
    wg.add(30)
    {
        let mutable i = 0
        while i < 10 {
            concurrently { function(k: integer, v: integer) {
                defer wg.done()
                m.store(k, v)
            }(i, i * 10) }
            i += 1
        }
    }
    {
        let mutable i = 0
        while i < 10 {
            concurrently { function(k: integer) {
                defer wg.done()
                {
                    let (value, ok) = m.load(k)
                    if ok {
                        t.logf("Key: %v, Value: %v\n", k, value)
                    } else {
                        t.logf("Key: %v not found\n", k)
                    }
                }
            }(i) }
            i += 1
        }
    }
    {
        let mutable i = 0
        while i < 10 {
            concurrently { function() {
                defer wg.done()
                m.clear()
            }() }
            i += 1
        }
    }
    wg.wait()
    m.clear()
    m.range(function(k: any, v: any) -> boolean {
        t.errorf("after Clear, Map contains (%v, %v); expected to be empty", k, v)
        return true
    })
}

//go:linkname test_map_clear_one_allocation sync.TestMapClearOneAllocation
export function test_map_clear_one_allocation(mutable t: &testing::T) {
    testenv::skip_if_optimization_off(t)
    let mutable m = sync::Map {}
    let allocs = testing::allocs_per_run(10, function() {
        m.clear()
    })
    if allocs > 1 {
        t.errorf("AllocsPerRun of m.Clear = %v; want 1", allocs)
    }
}

// Copyright 2016 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// Translated from go1.27.5 src/sync/map_bench_test.go
module sync_test

import fmt
import internal.sync as isync
import reflect
import sync
import sync.atomic
import testing
import unsafe as _

struct Bench {
    setup: (&testing::B, MapInterface) -> unit,
    per_g: (&testing::B, &testing::PB, integer, MapInterface) -> unit,
}

//go:linkname bench_map sync.benchMap
function bench_map(mutable b: &testing::B, bench: Bench) {
    for m in ([MapInterface; 4]) { &DeepCopyMap {}, &RWMutexMap {}, &isync::HashTrieMap<any, any> {}, &sync::Map {} } {
        b.run(fmt::sprintf("%T", m), function(mutable b: &testing::B) {
            m = assert_as<MapInterface>(reflect::new(reflect::type_of(m).elem()).interface())
            if bench.setup != nil {
                bench.setup(b, m)
            }
            b.report_allocs()
            b.reset_timer()
            let mutable i: int64 = 0
            b.run_parallel(function(pb: &testing::PB) {
                let id = (atomic::add_int64(&i, 1) - 1) as integer
                bench.per_g(b, pb, id * b.n, m)
            })
        })
    }
}

//go:linkname benchmark_map_load_mostly_hits sync.BenchmarkMapLoadMostlyHits
export function benchmark_map_load_mostly_hits(b: &testing::B) {
    const HITS = 1023
    const MISSES = 1
    bench_map(b, Bench { setup: function(_: &testing::B, m: MapInterface) {
        {
            let mutable i = 0
            while i < HITS {
                m.load_or_store(i, i)
                i += 1
            }
        }
        {
            let mutable i = 0
            while i < HITS * 2 {
                m.load(i % HITS)
                i += 1
            }
        }
    }, per_g: function(b: &testing::B, mutable pb: &testing::PB, mutable i: integer, m: MapInterface) {
        while pb.next() {
            m.load(i % (HITS + MISSES))
            i += 1
        }
    } })
}

//go:linkname benchmark_map_load_mostly_misses sync.BenchmarkMapLoadMostlyMisses
export function benchmark_map_load_mostly_misses(b: &testing::B) {
    const HITS = 1
    const MISSES = 1023
    bench_map(b, Bench { setup: function(_: &testing::B, m: MapInterface) {
        {
            let mutable i = 0
            while i < HITS {
                m.load_or_store(i, i)
                i += 1
            }
        }
        {
            let mutable i = 0
            while i < HITS * 2 {
                m.load(i % HITS)
                i += 1
            }
        }
    }, per_g: function(b: &testing::B, mutable pb: &testing::PB, mutable i: integer, m: MapInterface) {
        while pb.next() {
            m.load(i % (HITS + MISSES))
            i += 1
        }
    } })
}

//go:linkname benchmark_map_load_or_store_balanced sync.BenchmarkMapLoadOrStoreBalanced
export function benchmark_map_load_or_store_balanced(b: &testing::B) {
    const HITS = 128
    const MISSES = 128
    bench_map(b, Bench { setup: function(mutable b: &testing::B, m: MapInterface) {
        {
            let (_, ok) = try_as<&DeepCopyMap>(m)
            if ok {
                b.skip("DeepCopyMap has quadratic running time.")
            }
        }
        {
            let mutable i = 0
            while i < HITS {
                m.load_or_store(i, i)
                i += 1
            }
        }
        {
            let mutable i = 0
            while i < HITS * 2 {
                m.load(i % HITS)
                i += 1
            }
        }
    }, per_g: function(mutable b: &testing::B, mutable pb: &testing::PB, mutable i: integer, m: MapInterface) {
        while pb.next() {
            let j = i % (HITS + MISSES)
            if j < HITS {
                {
                    let (_, ok) = m.load_or_store(j, i)
                    if not ok {
                        b.fatalf("unexpected miss for %v", j)
                    }
                }
            } else {
                {
                    let (v, loaded) = m.load_or_store(i, i)
                    if loaded {
                        b.fatalf("failed to store %v: existing value %v", i, v)
                    }
                }
            }
            i += 1
        }
    } })
}

//go:linkname benchmark_map_load_or_store_unique sync.BenchmarkMapLoadOrStoreUnique
export function benchmark_map_load_or_store_unique(b: &testing::B) {
    bench_map(b, Bench { setup: function(mutable b: &testing::B, m: MapInterface) {
        {
            let (_, ok) = try_as<&DeepCopyMap>(m)
            if ok {
                b.skip("DeepCopyMap has quadratic running time.")
            }
        }
    }, per_g: function(b: &testing::B, mutable pb: &testing::PB, mutable i: integer, m: MapInterface) {
        while pb.next() {
            m.load_or_store(i, i)
            i += 1
        }
    } })
}

//go:linkname benchmark_map_load_or_store_collision sync.BenchmarkMapLoadOrStoreCollision
export function benchmark_map_load_or_store_collision(b: &testing::B) {
    bench_map(b, Bench { setup: function(_: &testing::B, m: MapInterface) {
        m.load_or_store(0, 0)
    }, per_g: function(b: &testing::B, mutable pb: &testing::PB, mutable i: integer, m: MapInterface) {
        while pb.next() {
            m.load_or_store(0, 0)
            i += 1
        }
    } })
}

//go:linkname benchmark_map_load_and_delete_balanced sync.BenchmarkMapLoadAndDeleteBalanced
export function benchmark_map_load_and_delete_balanced(b: &testing::B) {
    const HITS = 128
    const MISSES = 128
    bench_map(b, Bench { setup: function(mutable b: &testing::B, m: MapInterface) {
        {
            let (_, ok) = try_as<&DeepCopyMap>(m)
            if ok {
                b.skip("DeepCopyMap has quadratic running time.")
            }
        }
        {
            let mutable i = 0
            while i < HITS {
                m.load_or_store(i, i)
                i += 1
            }
        }
        {
            let mutable i = 0
            while i < HITS * 2 {
                m.load(i % HITS)
                i += 1
            }
        }
    }, per_g: function(b: &testing::B, mutable pb: &testing::PB, mutable i: integer, m: MapInterface) {
        while pb.next() {
            let j = i % (HITS + MISSES)
            if j < HITS {
                m.load_and_delete(j)
            } else {
                m.load_and_delete(i)
            }
            i += 1
        }
    } })
}

//go:linkname benchmark_map_load_and_delete_unique sync.BenchmarkMapLoadAndDeleteUnique
export function benchmark_map_load_and_delete_unique(b: &testing::B) {
    bench_map(b, Bench { setup: function(mutable b: &testing::B, m: MapInterface) {
        {
            let (_, ok) = try_as<&DeepCopyMap>(m)
            if ok {
                b.skip("DeepCopyMap has quadratic running time.")
            }
        }
    }, per_g: function(b: &testing::B, mutable pb: &testing::PB, mutable i: integer, m: MapInterface) {
        while pb.next() {
            m.load_and_delete(i)
            i += 1
        }
    } })
}

//go:linkname benchmark_map_load_and_delete_collision sync.BenchmarkMapLoadAndDeleteCollision
export function benchmark_map_load_and_delete_collision(b: &testing::B) {
    bench_map(b, Bench { setup: function(_: &testing::B, m: MapInterface) {
        m.load_or_store(0, 0)
    }, per_g: function(b: &testing::B, mutable pb: &testing::PB, mutable i: integer, m: MapInterface) {
        while pb.next() {
            {
                let (_, loaded) = m.load_and_delete(0)
                if loaded {
                    m.store(0, 0)
                }
            }
            i += 1
        }
    } })
}

//go:linkname benchmark_map_range sync.BenchmarkMapRange
export function benchmark_map_range(b: &testing::B) {
    const MAP_SIZE = 1 << 10
    bench_map(b, Bench { setup: function(_: &testing::B, m: MapInterface) {
        {
            let mutable i = 0
            while i < MAP_SIZE {
                m.store(i, i)
                i += 1
            }
        }
    }, per_g: function(b: &testing::B, mutable pb: &testing::PB, mutable i: integer, m: MapInterface) {
        while pb.next() {
            m.range(function(_: any, _: any) -> boolean {
                return true
            })
            i += 1
        }
    } })
}

//go:linkname benchmark_map_adversarial_alloc sync.BenchmarkMapAdversarialAlloc
// benchmark_map_adversarial_alloc tests performance when we store a new value
// immediately whenever the map is promoted to clean and otherwise load a
// unique, missing key.
// This forces the Load calls to always acquire the map's mutex.
export function benchmark_map_adversarial_alloc(b: &testing::B) {
    bench_map(b, Bench { per_g: function(b: &testing::B, mutable pb: &testing::PB, mutable i: integer, m: MapInterface) {
        let mutable stores: int64 = 0
        let mutable loads_since_store: int64 = 0
        while pb.next() {
            m.load(i)
            {
                loads_since_store += 1
                if loads_since_store > stores {
                    m.load_or_store(i, stores)
                    loads_since_store = 0
                    stores += 1
                }
            }
            i += 1
        }
    } })
}

//go:linkname benchmark_map_adversarial_delete sync.BenchmarkMapAdversarialDelete
// benchmark_map_adversarial_delete tests performance when we periodically delete
// one key and add a different one in a large map.
// This forces the Load calls to always acquire the map's mutex and periodically
// makes a full copy of the map despite changing only one entry.
export function benchmark_map_adversarial_delete(b: &testing::B) {
    const MAP_SIZE = 1 << 10
    bench_map(b, Bench { setup: function(_: &testing::B, m: MapInterface) {
        {
            let mutable i = 0
            while i < MAP_SIZE {
                m.store(i, i)
                i += 1
            }
        }
    }, per_g: function(b: &testing::B, mutable pb: &testing::PB, mutable i: integer, m: MapInterface) {
        while pb.next() {
            m.load(i)
            if i % MAP_SIZE == 0 {
                m.range(function(k: any, _: any) -> boolean {
                    m.delete(k)
                    return false
                })
                m.store(i, i)
            }
            i += 1
        }
    } })
}

//go:linkname benchmark_map_delete_collision sync.BenchmarkMapDeleteCollision
export function benchmark_map_delete_collision(b: &testing::B) {
    bench_map(b, Bench { setup: function(_: &testing::B, m: MapInterface) {
        m.load_or_store(0, 0)
    }, per_g: function(b: &testing::B, mutable pb: &testing::PB, mutable i: integer, m: MapInterface) {
        while pb.next() {
            m.delete(0)
            i += 1
        }
    } })
}

//go:linkname benchmark_map_swap_collision sync.BenchmarkMapSwapCollision
export function benchmark_map_swap_collision(b: &testing::B) {
    bench_map(b, Bench { setup: function(_: &testing::B, m: MapInterface) {
        m.load_or_store(0, 0)
    }, per_g: function(b: &testing::B, mutable pb: &testing::PB, mutable i: integer, m: MapInterface) {
        while pb.next() {
            m.swap(0, 0)
            i += 1
        }
    } })
}

//go:linkname benchmark_map_swap_mostly_hits sync.BenchmarkMapSwapMostlyHits
export function benchmark_map_swap_mostly_hits(b: &testing::B) {
    const HITS = 1023
    const MISSES = 1
    bench_map(b, Bench { setup: function(_: &testing::B, m: MapInterface) {
        {
            let mutable i = 0
            while i < HITS {
                m.load_or_store(i, i)
                i += 1
            }
        }
        {
            let mutable i = 0
            while i < HITS * 2 {
                m.load(i % HITS)
                i += 1
            }
        }
    }, per_g: function(b: &testing::B, mutable pb: &testing::PB, mutable i: integer, m: MapInterface) {
        while pb.next() {
            if i % (HITS + MISSES) < HITS {
                let v = i % (HITS + MISSES)
                m.swap(v, v)
            } else {
                m.swap(i, i)
                m.delete(i)
            }
            i += 1
        }
    } })
}

//go:linkname benchmark_map_swap_mostly_misses sync.BenchmarkMapSwapMostlyMisses
export function benchmark_map_swap_mostly_misses(b: &testing::B) {
    const HITS = 1
    const MISSES = 1023
    bench_map(b, Bench { setup: function(_: &testing::B, m: MapInterface) {
        {
            let mutable i = 0
            while i < HITS {
                m.load_or_store(i, i)
                i += 1
            }
        }
        {
            let mutable i = 0
            while i < HITS * 2 {
                m.load(i % HITS)
                i += 1
            }
        }
    }, per_g: function(b: &testing::B, mutable pb: &testing::PB, mutable i: integer, m: MapInterface) {
        while pb.next() {
            if i % (HITS + MISSES) < HITS {
                let v = i % (HITS + MISSES)
                m.swap(v, v)
            } else {
                m.swap(i, i)
                m.delete(i)
            }
            i += 1
        }
    } })
}

//go:linkname benchmark_map_compare_and_swap_collision sync.BenchmarkMapCompareAndSwapCollision
export function benchmark_map_compare_and_swap_collision(b: &testing::B) {
    bench_map(b, Bench { setup: function(_: &testing::B, m: MapInterface) {
        m.load_or_store(0, 0)
    }, per_g: function(b: &testing::B, mutable pb: &testing::PB, i: integer, m: MapInterface) {
        while pb.next() {
            if m.compare_and_swap(0, 0, 42) {
                m.compare_and_swap(0, 42, 0)
            }
        }
    } })
}

//go:linkname benchmark_map_compare_and_swap_no_existing_key sync.BenchmarkMapCompareAndSwapNoExistingKey
export function benchmark_map_compare_and_swap_no_existing_key(b: &testing::B) {
    bench_map(b, Bench { per_g: function(b: &testing::B, mutable pb: &testing::PB, mutable i: integer, m: MapInterface) {
        while pb.next() {
            if m.compare_and_swap(i, 0, 0) {
                m.delete(i)
            }
            i += 1
        }
    } })
}

//go:linkname benchmark_map_compare_and_swap_value_not_equal sync.BenchmarkMapCompareAndSwapValueNotEqual
export function benchmark_map_compare_and_swap_value_not_equal(b: &testing::B) {
    bench_map(b, Bench { setup: function(_: &testing::B, m: MapInterface) {
        m.store(0, 0)
    }, per_g: function(b: &testing::B, mutable pb: &testing::PB, mutable i: integer, m: MapInterface) {
        while pb.next() {
            m.compare_and_swap(0, 1, 2)
            i += 1
        }
    } })
}

//go:linkname benchmark_map_compare_and_swap_mostly_hits sync.BenchmarkMapCompareAndSwapMostlyHits
export function benchmark_map_compare_and_swap_mostly_hits(b: &testing::B) {
    const HITS = 1023
    const MISSES = 1
    bench_map(b, Bench { setup: function(mutable b: &testing::B, m: MapInterface) {
        {
            let (_, ok) = try_as<&DeepCopyMap>(m)
            if ok {
                b.skip("DeepCopyMap has quadratic running time.")
            }
        }
        {
            let mutable i = 0
            while i < HITS {
                m.load_or_store(i, i)
                i += 1
            }
        }
        {
            let mutable i = 0
            while i < HITS * 2 {
                m.load(i % HITS)
                i += 1
            }
        }
    }, per_g: function(b: &testing::B, mutable pb: &testing::PB, mutable i: integer, m: MapInterface) {
        while pb.next() {
            let mutable v = i
            if i % (HITS + MISSES) < HITS {
                v = i % (HITS + MISSES)
            }
            m.compare_and_swap(v, v, v)
            i += 1
        }
    } })
}

//go:linkname benchmark_map_compare_and_swap_mostly_misses sync.BenchmarkMapCompareAndSwapMostlyMisses
export function benchmark_map_compare_and_swap_mostly_misses(b: &testing::B) {
    const HITS = 1
    const MISSES = 1023
    bench_map(b, Bench { setup: function(_: &testing::B, m: MapInterface) {
        {
            let mutable i = 0
            while i < HITS {
                m.load_or_store(i, i)
                i += 1
            }
        }
        {
            let mutable i = 0
            while i < HITS * 2 {
                m.load(i % HITS)
                i += 1
            }
        }
    }, per_g: function(b: &testing::B, mutable pb: &testing::PB, mutable i: integer, m: MapInterface) {
        while pb.next() {
            let mutable v = i
            if i % (HITS + MISSES) < HITS {
                v = i % (HITS + MISSES)
            }
            m.compare_and_swap(v, v, v)
            i += 1
        }
    } })
}

//go:linkname benchmark_map_compare_and_delete_collision sync.BenchmarkMapCompareAndDeleteCollision
export function benchmark_map_compare_and_delete_collision(b: &testing::B) {
    bench_map(b, Bench { setup: function(_: &testing::B, m: MapInterface) {
        m.load_or_store(0, 0)
    }, per_g: function(b: &testing::B, mutable pb: &testing::PB, mutable i: integer, m: MapInterface) {
        while pb.next() {
            if m.compare_and_delete(0, 0) {
                m.store(0, 0)
            }
            i += 1
        }
    } })
}

//go:linkname benchmark_map_compare_and_delete_mostly_hits sync.BenchmarkMapCompareAndDeleteMostlyHits
export function benchmark_map_compare_and_delete_mostly_hits(b: &testing::B) {
    const HITS = 1023
    const MISSES = 1
    bench_map(b, Bench { setup: function(mutable b: &testing::B, m: MapInterface) {
        {
            let (_, ok) = try_as<&DeepCopyMap>(m)
            if ok {
                b.skip("DeepCopyMap has quadratic running time.")
            }
        }
        {
            let mutable i = 0
            while i < HITS {
                m.load_or_store(i, i)
                i += 1
            }
        }
        {
            let mutable i = 0
            while i < HITS * 2 {
                m.load(i % HITS)
                i += 1
            }
        }
    }, per_g: function(b: &testing::B, mutable pb: &testing::PB, mutable i: integer, m: MapInterface) {
        while pb.next() {
            let mutable v = i
            if i % (HITS + MISSES) < HITS {
                v = i % (HITS + MISSES)
            }
            if m.compare_and_delete(v, v) {
                m.store(v, v)
            }
            i += 1
        }
    } })
}

//go:linkname benchmark_map_compare_and_delete_mostly_misses sync.BenchmarkMapCompareAndDeleteMostlyMisses
export function benchmark_map_compare_and_delete_mostly_misses(b: &testing::B) {
    const HITS = 1
    const MISSES = 1023
    bench_map(b, Bench { setup: function(_: &testing::B, m: MapInterface) {
        {
            let mutable i = 0
            while i < HITS {
                m.load_or_store(i, i)
                i += 1
            }
        }
        {
            let mutable i = 0
            while i < HITS * 2 {
                m.load(i % HITS)
                i += 1
            }
        }
    }, per_g: function(b: &testing::B, mutable pb: &testing::PB, mutable i: integer, m: MapInterface) {
        while pb.next() {
            let mutable v = i
            if i % (HITS + MISSES) < HITS {
                v = i % (HITS + MISSES)
            }
            if m.compare_and_delete(v, v) {
                m.store(v, v)
            }
            i += 1
        }
    } })
}

//go:linkname benchmark_map_clear sync.BenchmarkMapClear
export function benchmark_map_clear(b: &testing::B) {
    bench_map(b, Bench { per_g: function(b: &testing::B, mutable pb: &testing::PB, mutable i: integer, m: MapInterface) {
        while pb.next() {
            let k = i % 256
            let v = i % 256
            m.clear()
            m.store(k, v)
            i += 1
        }
    } })
}

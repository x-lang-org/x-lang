// Copyright 2025 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// Translated from go1.27.5 src/internal/runtime/gc/scan/scan_test.go
module scan_test

import fmt
import internal.cpu
import internal.goarch
import internal.runtime.gc
import internal.runtime.gc.scan
import math.bits
import math.rand.v2 as rand
import slices
import sync
import testing
import unsafe

type ScanFunc = (unsafe::Pointer, &uintptr, &gc::ObjMask, uintptr, &gc::PtrMask) -> int32

//go:linkname test_scan_span_packed internal/runtime/gc/scan.testScanSpanPacked
function test_scan_span_packed(t: &testing::T, scan_f: ScanFunc) {
    let scan_r = scan::scan_span_packed_reference
    let (mutable mem, free) = make_mem(t, 1)
    defer free()
    for i in 0..<mem.length() {
        mem[i] = ((gc::PAGE_SIZE as integer) + i + 1) as uintptr
    }
    let mutable rnd = rand::new(rand::new_pcg(42, 42))
    let mutable ptrs: gc::PtrMask = gc::PtrMask::zero()
    for i in 0..<ptrs.length() {
        ptrs[i] = rnd.uint64() as uintptr
    }
    let mutable buf_f = ([uintptr])::with_length(gc::PAGE_WORDS)
    let mutable buf_r = ([uintptr])::with_length(gc::PAGE_WORDS)
    test_objs(t, function(mutable t: &testing::T, size_class: integer, objs: &gc::ObjMask) {
        let n_f = scan_f((&mem[0]) as unsafe::Pointer, &buf_f[0], objs, size_class as uintptr, &ptrs)
        let n_r = scan_r((&mem[0]) as unsafe::Pointer, &buf_r[0], objs, size_class as uintptr, &ptrs)
        if n_r != n_f {
            t.errorf("want %d count, got %d", n_r, n_f)
        } else if not slices::equal(buf_f[..<n_f], buf_r[..<n_r]) {
            t.errorf("want scanned pointers %d, got %d", buf_r[..<n_r], buf_f[..<n_f])
        }
    })
}

//go:linkname test_objs internal/runtime/gc/scan.testObjs
function test_objs(mutable t: &testing::T, f: (&testing::T, integer, &gc::ObjMask) -> unit) {
    for size_class in 0..<gc::NUM_SIZE_CLASSES {
        if size_class == 0 {
            continue
        }
        let size = gc::size_class_to_size[size_class] as uintptr
        if size > gc::MIN_SIZE_FOR_MALLOC_HEADER {
            break
        }
        t.run(fmt::sprintf("size=%d", size), function(mutable t: &testing::T) {
            // Scan a few objects near i to test boundary conditions.
            const OBJ_MASK = 0x101
            let n_obj = (gc::size_class_to_n_pages[size_class] as uintptr) * gc::PAGE_SIZE / size
            {
                let mutable i: uintptr = 0
                while i < n_obj - ((bits::len(OBJ_MASK) - 1) as uintptr) {
                    t.run(fmt::sprintf("objs=0x%x<<%d", OBJ_MASK, i), function(t: &testing::T) {
                        let mutable objs: gc::ObjMask = gc::ObjMask::zero()
                        objs[i / goarch::PTR_BITS] = OBJ_MASK << (i % goarch::PTR_BITS)
                        f(t, size_class, &objs)
                    })
                    i += 1
                }
            }
        })
    }
}

//go:linkname data_cache_sizes internal/runtime/gc/scan.dataCacheSizes
let data_cache_sizes = sync::once_value(function() -> [uintptr] {
    let cs = cpu::data_cache_sizes()
    for (i, c) in cs {
        fmt::printf("# L%d cache: %d (%d Go pages)\n", i + 1, c, c / gc::PAGE_SIZE)
    }
    return cs
})

//go:linkname benchmark_scan_span_packed internal/runtime/gc/scan.BenchmarkScanSpanPacked
export function benchmark_scan_span_packed(b: &testing::B) {
    benchmark_cache_sizes(b, benchmark_scan_span_packed_all_size_classes)
}

//go:linkname benchmark_cache_sizes internal/runtime/gc/scan.benchmarkCacheSizes
function benchmark_cache_sizes(mutable b: &testing::B, fn: (&testing::B, integer) -> unit) {
    let cache_sizes = data_cache_sizes()
    b.run("cache=tiny/pages=1", function(b: &testing::B) {
        fn(b, 1)
    })
    for (i, cache_bytes) in cache_sizes {
        let pages = ((cache_bytes * 3 / 4) as integer) / gc::PAGE_SIZE
        b.run(fmt::sprintf("cache=L%d/pages=%d", i + 1, pages), function(b: &testing::B) {
            fn(b, pages)
        })
    }
    if cache_sizes.length() == 0 {
        return
    }
    let ram_pages = ((cache_sizes[cache_sizes.length() - 1] * 3 / 2) as integer) / gc::PAGE_SIZE
    b.run(fmt::sprintf("cache=ram/pages=%d", ram_pages), function(b: &testing::B) {
        fn(b, ram_pages)
    })
}

//go:linkname benchmark_scan_span_packed_all_size_classes internal/runtime/gc/scan.benchmarkScanSpanPackedAllSizeClasses
function benchmark_scan_span_packed_all_size_classes(mutable b: &testing::B, n_pages: integer) {
    for sc in 0..<gc::NUM_SIZE_CLASSES {
        if sc == 0 {
            continue
        }
        let size = gc::size_class_to_size[sc]
        if size >= gc::MIN_SIZE_FOR_MALLOC_HEADER {
            break
        }
        b.run(fmt::sprintf("sizeclass=%d", sc), function(b: &testing::B) {
            benchmark_scan_span_packed_inner(b, n_pages, sc)
        })
    }
}

//go:linkname benchmark_scan_span_packed_inner internal/runtime/gc/scan.benchmarkScanSpanPacked
function benchmark_scan_span_packed_inner(mutable b: &testing::B, n_pages: integer, size_class: integer) {
    let mutable rnd = rand::new(rand::new_pcg(42, 42))
    let (mutable mem, free) = make_mem(b, n_pages)
    defer free()
    for i in 0..<mem.length() {
        mem[i] = ((gc::PAGE_SIZE as integer) + i + 1) as uintptr
    }
    let mutable ptrs = ([gc::PtrMask])::with_length(n_pages)
    for i in 0..<ptrs.length() {
        for j in 0..<ptrs[i].length() {
            ptrs[i][j] = rnd.uint64() as uintptr
        }
    }
    let page_order = rnd.perm(n_pages)
    let mutable buf = ([uintptr])::with_length(gc::PAGE_WORDS)
    let obj_bytes = gc::size_class_to_size[size_class] as uintptr
    let n_obj = gc::PAGE_SIZE / obj_bytes
    let mark_order = rnd.perm(n_obj as integer)
    const STEPS = 11
    {
        let mutable i = 0
        while i < STEPS {
            let frac = (i as float) / ((STEPS - 1) as float)
            let n_marks = ((mark_order.length() as float) * frac + 0.5) as integer
            let mutable obj_marks: gc::ObjMask = gc::ObjMask::zero()
            for mark in mark_order[..<n_marks] {
                obj_marks[mark / goarch::PTR_BITS] |= 1 << (mark % goarch::PTR_BITS)
            }
            let mutable grey_clusters = 0
            for page in 0..<ptrs.length() {
                grey_clusters += count_grey_clusters(size_class, &obj_marks, &ptrs[page])
            }
            let avg_bytes = (grey_clusters as int64) * (cpu::cache_line_size as int64) / (ptrs.length() as int64)
            b.run(fmt::sprintf("pct=%d", (100 * frac) as integer), function(mutable b: &testing::B) {
                b.run("impl=Reference", function(mutable b: &testing::B) {
                    b.set_bytes(avg_bytes)
                    for i in 0..<b.n {
                        let page = page_order[i % page_order.length()]
                        scan::scan_span_packed_reference((&mem[gc::PAGE_WORDS * page]) as unsafe::Pointer, &buf[0], &obj_marks, size_class as uintptr, &ptrs[page])
                    }
                })
                b.run("impl=Go", function(mutable b: &testing::B) {
                    b.set_bytes(avg_bytes)
                    for i in 0..<b.n {
                        let page = page_order[i % page_order.length()]
                        scan::scan_span_packed_go((&mem[gc::PAGE_WORDS * page]) as unsafe::Pointer, &buf[0], &obj_marks, size_class as uintptr, &ptrs[page])
                    }
                })
                if scan::has_fast_scan_span_packed() {
                    b.run("impl=Platform", function(mutable b: &testing::B) {
                        b.set_bytes(avg_bytes)
                        for i in 0..<b.n {
                            let page = page_order[i % page_order.length()]
                            scan::scan_span_packed((&mem[gc::PAGE_WORDS * page]) as unsafe::Pointer, &buf[0], &obj_marks, size_class as uintptr, &ptrs[page])
                        }
                    })
                }
            })
            i += 1
        }
    }
}

//go:linkname count_grey_clusters internal/runtime/gc/scan.countGreyClusters
function count_grey_clusters(size_class: integer, obj_marks: &gc::ObjMask, ptr_mask: &gc::PtrMask) -> integer {
    let mutable clusters = 0
    let mutable last_cluster = -1
    let expand_by = (gc::size_class_to_size[size_class] as uintptr) / goarch::PTR_SIZE
    for word in 0..<gc::PAGE_WORDS {
        let obj_i = (word as uintptr) / expand_by
        if obj_marks[obj_i / goarch::PTR_BITS] & (1 << (obj_i % goarch::PTR_BITS)) == 0 {
            continue
        }
        if ptr_mask[word / goarch::PTR_BITS] & (1 << (word % goarch::PTR_BITS)) == 0 {
            continue
        }
        let c = word * 8 / goarch::PTR_BITS
        if c != last_cluster {
            last_cluster = c
            clusters += 1
        }
    }
    return clusters
}

//go:linkname benchmark_scan_max_bandwidth internal/runtime/gc/scan.BenchmarkScanMaxBandwidth
export function benchmark_scan_max_bandwidth(b: &testing::B) {
    benchmark_cache_sizes(b, function(mutable b: &testing::B, heap_pages: integer) {
        let (mutable mem, free) = make_mem(b, heap_pages)
        defer free()
        for i in 0..<mem.length() {
            mem[i] = ((gc::PAGE_SIZE as integer) + i + 1) as uintptr
        }
        let buf = ([uintptr])::with_length(gc::PAGE_WORDS)
        let mutable rnd = rand::new(rand::new_pcg(42, 42))
        let page_order = rnd.perm(heap_pages)
        b.set_bytes(gc::PAGE_SIZE as int64)
        b.reset_timer()
        for i in 0..<b.n {
            let page = page_order[i % page_order.length()]
            buf.copy_from(mem[gc::PAGE_WORDS * page..])
        }
    })
}

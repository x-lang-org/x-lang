// Copyright 2019 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// X 0.0.2 — src/runtime/mpagecache_test.x
module runtime_test

import internal.goos
import math.rand
import runtime as .
import testing
import runtime as runtime_pkg

function check_page_cache(mutable t: &testing::T, mutable got: PageCache, mutable want: PageCache) {
    if got.base() != want.base() {
        t.errorf("bad pageCache base: got 0x%x, want 0x%x", got.base(), want.base())
    }
    if got.cache() != want.cache() {
        t.errorf("bad pageCache bits: got %016x, want %016x", got.base(), want.base())
    }
    if got.scav() != want.scav() {
        t.errorf("bad pageCache scav: got %016x, want %016x", got.scav(), want.scav())
    }
}

export function test_page_cache_alloc(mutable t: &testing::T) {
    let base = page_base(base_chunk_idx, 0)
    struct Hit {
        npages: uintptr,
        base: uintptr,
        scav: uintptr,
    }
    let tests: {string: struct { cache: PageCache, hits: [Hit] }} = {
        "Empty": struct { cache: runtime_pkg::PageCache, hits: [Hit] } { cache: new_page_cache(base, 0, 0), hits: [
            Hit { npages: 1, base: 0, scav: 0 }, Hit { npages: 2, base: 0, scav: 0 },
            Hit { npages: 3, base: 0, scav: 0 }, Hit { npages: 4, base: 0, scav: 0 },
            Hit { npages: 5, base: 0, scav: 0 }, Hit { npages: 11, base: 0, scav: 0 },
            Hit { npages: 12, base: 0, scav: 0 }, Hit { npages: 16, base: 0, scav: 0 },
            Hit { npages: 27, base: 0, scav: 0 }, Hit { npages: 32, base: 0, scav: 0 },
            Hit { npages: 43, base: 0, scav: 0 }, Hit { npages: 57, base: 0, scav: 0 },
            Hit { npages: 64, base: 0, scav: 0 }, Hit { npages: 121, base: 0, scav: 0 }
        ] },
        "Lo1": struct { cache: runtime_pkg::PageCache, hits: [Hit] } { cache: new_page_cache(base, 0x1, 0x1), hits: [Hit { npages: 1, base: base, scav: PAGE_SIZE }, Hit { npages: 1, base: 0, scav: 0 }, Hit { npages: 10, base: 0, scav: 0 }] },
        "Hi1": struct { cache: runtime_pkg::PageCache, hits: [Hit] } { cache: new_page_cache(base, 0x1 << 63, 0x1), hits: [Hit { npages: 1, base: base + 63 * PAGE_SIZE, scav: 0 }, Hit { npages: 1, base: 0, scav: 0 }, Hit { npages: 10, base: 0, scav: 0 }] },
        "Swiss1": struct { cache: runtime_pkg::PageCache, hits: [Hit] } { cache: new_page_cache(base, 0x20005555, 0x5505), hits: [
            Hit { npages: 2, base: 0, scav: 0 }, Hit { npages: 1, base: base, scav: PAGE_SIZE },
            Hit { npages: 1, base: base + 2 * PAGE_SIZE, scav: PAGE_SIZE },
            Hit { npages: 1, base: base + 4 * PAGE_SIZE, scav: 0 },
            Hit { npages: 1, base: base + 6 * PAGE_SIZE, scav: 0 },
            Hit { npages: 1, base: base + 8 * PAGE_SIZE, scav: PAGE_SIZE },
            Hit { npages: 1, base: base + 10 * PAGE_SIZE, scav: PAGE_SIZE },
            Hit { npages: 1, base: base + 12 * PAGE_SIZE, scav: PAGE_SIZE },
            Hit { npages: 1, base: base + 14 * PAGE_SIZE, scav: PAGE_SIZE },
            Hit { npages: 1, base: base + 29 * PAGE_SIZE, scav: 0 },
            Hit { npages: 1, base: 0, scav: 0 }, Hit { npages: 10, base: 0, scav: 0 }
        ] },
        "Lo2": struct { cache: runtime_pkg::PageCache, hits: [Hit] } { cache: new_page_cache(base, 0x3, 0x2 << 62), hits: [Hit { npages: 2, base: base, scav: 0 }, Hit { npages: 2, base: 0, scav: 0 }, Hit { npages: 1, base: 0, scav: 0 }] },
        "Hi2": struct { cache: runtime_pkg::PageCache, hits: [Hit] } { cache: new_page_cache(base, 0x3 << 62, 0x3 << 62), hits: [Hit { npages: 2, base: base + 62 * PAGE_SIZE, scav: 2 * PAGE_SIZE }, Hit { npages: 2, base: 0, scav: 0 }, Hit { npages: 1, base: 0, scav: 0 }] },
        "Swiss2": struct { cache: runtime_pkg::PageCache, hits: [Hit] } { cache: new_page_cache(base, 0x3333 << 31, 0x3030 << 31), hits: [
            Hit { npages: 2, base: base + 31 * PAGE_SIZE, scav: 0 },
            Hit { npages: 2, base: base + 35 * PAGE_SIZE, scav: 2 * PAGE_SIZE },
            Hit { npages: 2, base: base + 39 * PAGE_SIZE, scav: 0 },
            Hit { npages: 2, base: base + 43 * PAGE_SIZE, scav: 2 * PAGE_SIZE },
            Hit { npages: 2, base: 0, scav: 0 }
        ] },
        "Hi53": struct { cache: runtime_pkg::PageCache, hits: [Hit] } { cache: new_page_cache(base, (((1 as uint64) << 53) - 1) << 10, (((1 as uint64) << 16) - 1) << 10), hits: [Hit { npages: 53, base: base + 10 * PAGE_SIZE, scav: 16 * PAGE_SIZE }, Hit { npages: 53, base: 0, scav: 0 }, Hit { npages: 1, base: 0, scav: 0 }] },
        "Full53": struct { cache: runtime_pkg::PageCache, hits: [Hit] } { cache: new_page_cache(base, ~(0 as uint64), (((1 as uint64) << 16) - 1) << 10), hits: [Hit { npages: 53, base: base, scav: 16 * PAGE_SIZE }, Hit { npages: 53, base: 0, scav: 0 }, Hit { npages: 1, base: base + 53 * PAGE_SIZE, scav: 0 }] },
        "Full64": struct { cache: runtime_pkg::PageCache, hits: [Hit] } { cache: new_page_cache(base, ~(0 as uint64), ~(0 as uint64)), hits: [Hit { npages: 64, base: base, scav: 64 * PAGE_SIZE }, Hit { npages: 64, base: 0, scav: 0 }, Hit { npages: 1, base: 0, scav: 0 }] },
        "FullMixed": struct { cache: runtime_pkg::PageCache, hits: [Hit] } { cache: new_page_cache(base, ~(0 as uint64), ~(0 as uint64)), hits: [
            Hit { npages: 5, base: base, scav: 5 * PAGE_SIZE },
            Hit { npages: 7, base: base + 5 * PAGE_SIZE, scav: 7 * PAGE_SIZE },
            Hit { npages: 1, base: base + 12 * PAGE_SIZE, scav: 1 * PAGE_SIZE },
            Hit { npages: 23, base: base + 13 * PAGE_SIZE, scav: 23 * PAGE_SIZE },
            Hit { npages: 63, base: 0, scav: 0 },
            Hit { npages: 3, base: base + 36 * PAGE_SIZE, scav: 3 * PAGE_SIZE },
            Hit { npages: 3, base: base + 39 * PAGE_SIZE, scav: 3 * PAGE_SIZE },
            Hit { npages: 3, base: base + 42 * PAGE_SIZE, scav: 3 * PAGE_SIZE },
            Hit { npages: 12, base: base + 45 * PAGE_SIZE, scav: 12 * PAGE_SIZE },
            Hit { npages: 11, base: 0, scav: 0 },
            Hit { npages: 4, base: base + 57 * PAGE_SIZE, scav: 4 * PAGE_SIZE },
            Hit { npages: 4, base: 0, scav: 0 }, Hit { npages: 6, base: 0, scav: 0 },
            Hit { npages: 36, base: 0, scav: 0 },
            Hit { npages: 2, base: base + 61 * PAGE_SIZE, scav: 2 * PAGE_SIZE },
            Hit { npages: 3, base: 0, scav: 0 },
            Hit { npages: 1, base: base + 63 * PAGE_SIZE, scav: 1 * PAGE_SIZE },
            Hit { npages: 4, base: 0, scav: 0 }, Hit { npages: 2, base: 0, scav: 0 },
            Hit { npages: 62, base: 0, scav: 0 }, Hit { npages: 1, base: 0, scav: 0 }
        ] },
    }
    for (name, test) in tests {
        t.run(name, function(mutable t: &testing::T) {
            let mutable c = test.cache
            for (i, h) in test.hits {
                let (b, s) = c.alloc(h.npages)
                if b != h.base {
                    t.fatalf("bad alloc base #%d: got 0x%x, want 0x%x", i, b, h.base)
                }
                if s != h.scav {
                    t.fatalf("bad alloc scav #%d: got %d, want %d", i, s, h.scav)
                }
            }
        })
    }
}

export function test_page_cache_flush(mutable t: &testing::T) {
    if GOOS == "openbsd" and testing::short() {
        t.skip("skipping because virtual memory is limited; see #36210")
    }
    let bits64_to_bit_ranges = function(bits: uint64, base: uint) -> [BitRange] {
        let mutable ranges: [BitRange] = nil
        let mutable start = 0 as uint
        let mutable size = 0 as uint
        {
            let mutable i = 0
            while i < 64 {
                if bits & (1 << i) != 0 {
                    if size == 0 {
                        start = (i as uint) + base
                    }
                    size += 1
                } else {
                    if size != 0 {
                        ranges = ranges.appending(BitRange { i: start, n: size })
                        size = 0
                    }
                }
                i += 1
            }
        }
        if size != 0 {
            ranges = ranges.appending(BitRange { i: start, n: size })
        }
        return ranges
    }
    let run_test = function(mutable t: &testing::T, base: uint, cache: uint64, scav: uint64) {
        let before_alloc: {ChunkIdx: [BitRange]} = { base_chunk_idx: [runtime_pkg::BitRange { i: base, n: 64 }] }
        let before_scav: {ChunkIdx: [BitRange]} = { base_chunk_idx: ([runtime_pkg::BitRange])::with_length(0) }
        let b = new_page_alloc(before_alloc, before_scav)
        defer free_page_alloc(b)
        let mutable c = new_page_cache(page_base(base_chunk_idx, base), cache, scav)
        c.flush(b)
        if not c.empty() {
            t.errorf("pageCache flush did not clear cache")
        }
        let after_alloc: {ChunkIdx: [BitRange]} = { base_chunk_idx: bits64_to_bit_ranges(~cache, base) }
        let after_scav: {ChunkIdx: [BitRange]} = { base_chunk_idx: bits64_to_bit_ranges(scav, base) }
        let want = new_page_alloc(after_alloc, after_scav)
        defer free_page_alloc(want)
        check_page_alloc(t, want, b)
    }
    run_test(t, 0, 0, 0)
    run_test(t, 0, ~(0 as uint64), ~(0 as uint64))
    {
        let mutable i = 0
        while i < 100 {
            let base = (rand::intn(PALLOC_CHUNK_PAGES / 64) as uint) * 64
            let cache = rand::uint64_val()
            let scav = rand::uint64_val() & cache
            run_test(t, base, cache, scav)
            i += 1
        }
    }
}

export function test_page_alloc_alloc_to_cache(mutable t: &testing::T) {
    if GOOS == "openbsd" and testing::short() {
        t.skip("skipping because virtual memory is limited; see #36210")
    }
    struct Test {
        before_alloc: {ChunkIdx: [BitRange]},
        before_scav: {ChunkIdx: [BitRange]},
        hits: [PageCache],
        after_alloc: {ChunkIdx: [BitRange]},
        after_scav: {ChunkIdx: [BitRange]},
    }
    let mutable tests: {string: Test} = {
        "ManyArena": Test {
            before_alloc: {
                base_chunk_idx: [runtime_pkg::BitRange { i: 0, n: PALLOC_CHUNK_PAGES }],
                base_chunk_idx + 1: [runtime_pkg::BitRange { i: 0, n: PALLOC_CHUNK_PAGES }],
                base_chunk_idx + 2: [runtime_pkg::BitRange { i: 0, n: PALLOC_CHUNK_PAGES - 64 }],
            },
            before_scav: {
                base_chunk_idx: [runtime_pkg::BitRange { i: 0, n: PALLOC_CHUNK_PAGES }],
                base_chunk_idx + 1: [runtime_pkg::BitRange { i: 0, n: PALLOC_CHUNK_PAGES }],
                base_chunk_idx + 2: ([runtime_pkg::BitRange])::with_length(0),
            },
            hits: [new_page_cache(page_base(base_chunk_idx + 2, PALLOC_CHUNK_PAGES - 64), ~(0 as uint64), 0)],
            after_alloc: {
                base_chunk_idx: [runtime_pkg::BitRange { i: 0, n: PALLOC_CHUNK_PAGES }],
                base_chunk_idx + 1: [runtime_pkg::BitRange { i: 0, n: PALLOC_CHUNK_PAGES }],
                base_chunk_idx + 2: [runtime_pkg::BitRange { i: 0, n: PALLOC_CHUNK_PAGES }],
            },
        },
        "Fail": Test { before_alloc: { base_chunk_idx: [runtime_pkg::BitRange { i: 0, n: PALLOC_CHUNK_PAGES }] }, hits: [new_page_cache(0, 0, 0), new_page_cache(0, 0, 0), new_page_cache(0, 0, 0)], after_alloc: { base_chunk_idx: [runtime_pkg::BitRange { i: 0, n: PALLOC_CHUNK_PAGES }] } },
        "RetainScavBits": Test {
            before_alloc: { base_chunk_idx: [runtime_pkg::BitRange { i: 0, n: 1 }, runtime_pkg::BitRange { i: 10, n: 2 }] },
            before_scav: { base_chunk_idx: [runtime_pkg::BitRange { i: 0, n: 4 }, runtime_pkg::BitRange { i: 11, n: 1 }] },
            hits: [new_page_cache(page_base(base_chunk_idx, 0), ~((0x1 | (0x3 << 10)) as uint64), 0x7 << 1)],
            after_alloc: { base_chunk_idx: [runtime_pkg::BitRange { i: 0, n: 64 }] },
            after_scav: { base_chunk_idx: [runtime_pkg::BitRange { i: 0, n: 1 }, runtime_pkg::BitRange { i: 11, n: 1 }] },
        },
    }
    if PALLOC_CHUNK_PAGES >= 512 {
        tests["AllFree"] = Test {
            before_alloc: { base_chunk_idx: ([runtime_pkg::BitRange])::with_length(0) },
            before_scav: { base_chunk_idx: [runtime_pkg::BitRange { i: 1, n: 1 }, runtime_pkg::BitRange { i: 64, n: 64 }] },
            hits: [new_page_cache(page_base(base_chunk_idx, 0), ~(0 as uint64), 0x2), new_page_cache(page_base(base_chunk_idx, 64), ~(0 as uint64), ~(0 as uint64)), new_page_cache(page_base(base_chunk_idx, 128), ~(0 as uint64), 0), new_page_cache(page_base(base_chunk_idx, 192), ~(0 as uint64), 0)],
            after_alloc: { base_chunk_idx: [runtime_pkg::BitRange { i: 0, n: 256 }] },
        }
        tests["NotContiguous"] = Test {
            before_alloc: { base_chunk_idx: [runtime_pkg::BitRange { i: 0, n: PALLOC_CHUNK_PAGES }], base_chunk_idx + 0xff: [runtime_pkg::BitRange { i: 0, n: 0 }] },
            before_scav: { base_chunk_idx: [runtime_pkg::BitRange { i: 0, n: PALLOC_CHUNK_PAGES }], base_chunk_idx + 0xff: [runtime_pkg::BitRange { i: 31, n: 67 }] },
            hits: [new_page_cache(page_base(base_chunk_idx + 0xff, 0), ~(0 as uint64), (((1 as uint64) << 33) - 1) << 31)],
            after_alloc: { base_chunk_idx: [runtime_pkg::BitRange { i: 0, n: PALLOC_CHUNK_PAGES }], base_chunk_idx + 0xff: [runtime_pkg::BitRange { i: 0, n: 64 }] },
            after_scav: { base_chunk_idx: [runtime_pkg::BitRange { i: 0, n: PALLOC_CHUNK_PAGES }], base_chunk_idx + 0xff: [runtime_pkg::BitRange { i: 64, n: 34 }] },
        }
        tests["First"] = Test {
            before_alloc: { base_chunk_idx: [runtime_pkg::BitRange { i: 0, n: 32 }, runtime_pkg::BitRange { i: 33, n: 31 }, runtime_pkg::BitRange { i: 96, n: 32 }] },
            before_scav: { base_chunk_idx: [runtime_pkg::BitRange { i: 1, n: 4 }, runtime_pkg::BitRange { i: 31, n: 5 }, runtime_pkg::BitRange { i: 66, n: 2 }] },
            hits: [new_page_cache(page_base(base_chunk_idx, 0), 1 << 32, 1 << 32), new_page_cache(page_base(base_chunk_idx, 64), ((1 as uint64) << 32) - 1, 0x3 << 2)],
            after_alloc: { base_chunk_idx: [runtime_pkg::BitRange { i: 0, n: 128 }] },
        }
    }
    if PAGE_ALLOC64_BIT != 0 and goos::IS_IOS == 0 {
        const CHUNK_IDX_BIG_JUMP = 0x100000
        let sums_per_phys_page = (phys_page_size / PALLOC_SUM_BYTES) as ChunkIdx
        let base_chunk_idx_1 = base_chunk_idx & ~(sums_per_phys_page - 1)
        tests["DiscontiguousMappedSumBoundary"] = Test {
            before_alloc: { base_chunk_idx_1 + sums_per_phys_page - 1: [runtime_pkg::BitRange { i: 0, n: PALLOC_CHUNK_PAGES - 1 }], base_chunk_idx_1 + CHUNK_IDX_BIG_JUMP: [runtime_pkg::BitRange { i: 1, n: PALLOC_CHUNK_PAGES - 1 }] },
            before_scav: { base_chunk_idx_1 + sums_per_phys_page - 1: ([runtime_pkg::BitRange])::with_length(0), base_chunk_idx_1 + CHUNK_IDX_BIG_JUMP: ([runtime_pkg::BitRange])::with_length(0) },
            hits: [new_page_cache(page_base(base_chunk_idx_1 + sums_per_phys_page - 1, PALLOC_CHUNK_PAGES - 64), 1 << 63, 0), new_page_cache(page_base(base_chunk_idx_1 + CHUNK_IDX_BIG_JUMP, 0), 1, 0), new_page_cache(0, 0, 0)],
            after_alloc: { base_chunk_idx_1 + sums_per_phys_page - 1: [runtime_pkg::BitRange { i: 0, n: PALLOC_CHUNK_PAGES }], base_chunk_idx_1 + CHUNK_IDX_BIG_JUMP: [runtime_pkg::BitRange { i: 0, n: PALLOC_CHUNK_PAGES }] },
        }
    }
    for (name, v) in tests {
        t.run(name, function(mutable t: &testing::T) {
            let mutable b = new_page_alloc(v.before_alloc, v.before_scav)
            defer free_page_alloc(b)
            for expect in v.hits {
                check_page_cache(t, b.alloc_to_cache(), expect)
                if t.failed() {
                    return
                }
            }
            let want = new_page_alloc(v.after_alloc, v.after_scav)
            defer free_page_alloc(want)
            check_page_alloc(t, want, b)
        })
    }
}

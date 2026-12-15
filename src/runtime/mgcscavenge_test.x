// Copyright 2019 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// X 0.0.1 — src/runtime/mgcscavenge_test.x
module runtime_test

import fmt
import internal.goos
import internal.runtime.atomic
import math
import math.rand
import runtime as .
import testing
import time
import runtime as runtime_pkg

// make_palloc_data produces an initialized PallocData by setting
// the ranges of described in alloc and scavenge.
function make_palloc_data(alloc: [BitRange], scavenged: [BitRange]) -> &PallocData {
    let mutable b = &PallocData {}
    for v in alloc {
        if v.n == 0 {
            continue
        }
        b.alloc_range(v.i, v.n)
    }
    for v in scavenged {
        if v.n == 0 {
            continue
        }
        b.scavenged_set_range(v.i, v.n)
    }
    return b
}

export function test_fill_aligned(mutable t: &testing::T) {
    let fill_aligned_slow = function(x: uint64, m: uint) -> uint64 {
        if m == 1 {
            return x
        }
        let mutable out = 0 as uint64
        {
            let mutable i = 0 as uint
            while i < 64 {
                {
                    let mutable j = 0 as uint
                    while j < m {
                        if x & ((1 as uint64) << (i + j)) != 0 {
                            out |= (((1 as uint64) << m) - 1) << i
                            break
                        }
                        j += 1
                    }
                }
                i += m
            }
        }
        return out
    }
    let check = function(x: uint64, m: uint) {
        let want = fill_aligned_slow(x, m)
        {
            let got = fill_aligned(x, m)
            if got != want {
                t.logf("got:  %064b", got)
                t.logf("want: %064b", want)
                t.errorf("bad fillAligned(%016x, %d)", x, m)
            }
        }
    }
    {
        let mutable m = 1 as uint
        while m <= 64 {
            let tests: [uint64] = [
                0x0000000000000000, 0x00000000ffffffff, 0xffffffff00000000, 0x8000000000000001,
                0xf00000000000000f, 0xf00000010050000f, 0xffffffffffffffff, 0x0000000000000001,
                0x0000000000000002, 0x0000000000000008, (1 as uint64) << (m - 1), (1 as uint64) << m,
                0xb02b9effcf137016, 0x3975a076a9fbff18, 0x0f8c88ec3b81506e, 0x60f14d80ef2fa0e6
            ]
            for test in tests {
                check(test, m)
            }
            {
                let mutable i = 0
                while i < 1000 {
                    check(rand::uint64_val(), m)
                    if m > 1 {
                        let mutable val = 0 as uint64
                        {
                            let mutable n = 0 as uint
                            while n < 64 {
                                if rand::uint64_val() % 2 == 0 {
                                    val |= (rand::uint64_val() & ((1 << m) - 1)) << n
                                }
                                n += m
                            }
                        }
                        check(val, m)
                    }
                    i += 1
                }
            }
            m *= 2
        }
    }
}

export function test_palloc_data_find_scavenge_candidate(mutable t: &testing::T) {
    struct Test {
        alloc: [BitRange],
        scavenged: [BitRange],
        min: uintptr,
        max: uintptr,
        want: BitRange,
    }
    let mutable tests: {string: Test} = { "MixedMin1": Test {
        alloc: [runtime_pkg::BitRange { i: 0, n: 40 }, runtime_pkg::BitRange { i: 42, n: PALLOC_CHUNK_PAGES - 42 }],
        scavenged: [runtime_pkg::BitRange { i: 0, n: 41 }, runtime_pkg::BitRange { i: 42, n: PALLOC_CHUNK_PAGES - 42 }],
        min: 1,
        max: PALLOC_CHUNK_PAGES,
        want: BitRange { i: 41, n: 1 },
    } }
    if PALLOC_CHUNK_PAGES >= 512 {
        let palloc_chunk_pages: uint = PALLOC_CHUNK_PAGES
        tests["MultiMin1"] = Test {
            alloc: [runtime_pkg::BitRange { i: 0, n: 63 }, runtime_pkg::BitRange { i: 65, n: 20 }, runtime_pkg::BitRange { i: 87, n: palloc_chunk_pages - 87 }],
            scavenged: [runtime_pkg::BitRange { i: 86, n: 1 }],
            min: 1,
            max: PALLOC_CHUNK_PAGES,
            want: BitRange { i: 85, n: 1 },
        }
    }
    {
        let mutable m = 1 as uintptr
        while m <= 64 {
            let suffix = fmt::sprintf("Min%d", m)
            tests["AllFree" + suffix] = Test { min: m, max: PALLOC_CHUNK_PAGES, want: BitRange { i: 0, n: PALLOC_CHUNK_PAGES } }
            tests["AllScavenged" + suffix] = Test {
                scavenged: [runtime_pkg::BitRange { i: 0, n: PALLOC_CHUNK_PAGES }],
                min: m,
                max: PALLOC_CHUNK_PAGES,
                want: BitRange { i: 0, n: 0 },
            }
            tests["NoneFree" + suffix] = Test {
                alloc: [runtime_pkg::BitRange { i: 0, n: PALLOC_CHUNK_PAGES }],
                scavenged: [runtime_pkg::BitRange { i: PALLOC_CHUNK_PAGES / 2, n: PALLOC_CHUNK_PAGES / 2 }],
                min: m,
                max: PALLOC_CHUNK_PAGES,
                want: BitRange { i: 0, n: 0 },
            }
            tests["StartFree" + suffix] = Test {
                alloc: [runtime_pkg::BitRange { i: m as uint, n: PALLOC_CHUNK_PAGES - (m as uint) }],
                min: m,
                max: PALLOC_CHUNK_PAGES,
                want: BitRange { i: 0, n: m as uint },
            }
            tests["EndFree" + suffix] = Test {
                alloc: [runtime_pkg::BitRange { i: 0, n: PALLOC_CHUNK_PAGES - (m as uint) }],
                min: m,
                max: PALLOC_CHUNK_PAGES,
                want: BitRange { i: PALLOC_CHUNK_PAGES - (m as uint), n: m as uint },
            }
            if PALLOC_CHUNK_PAGES >= 512 {
                tests["Straddle64" + suffix] = Test {
                    alloc: [runtime_pkg::BitRange { i: 0, n: 64 - (m as uint) }, runtime_pkg::BitRange { i: 64 + (m as uint), n: PALLOC_CHUNK_PAGES - (64 + (m as uint)) }],
                    min: m,
                    max: 2 * m,
                    want: BitRange { i: 64 - (m as uint), n: 2 * (m as uint) },
                }
                tests["BottomEdge64WithFull" + suffix] = Test {
                    alloc: [runtime_pkg::BitRange { i: 64, n: 64 }, runtime_pkg::BitRange { i: 128 + 3 * (m as uint), n: PALLOC_CHUNK_PAGES - (128 + 3 * (m as uint)) }],
                    scavenged: [runtime_pkg::BitRange { i: 1, n: 10 }],
                    min: m,
                    max: 3 * m,
                    want: BitRange { i: 128, n: 3 * (m as uint) },
                }
                tests["BottomEdge64WithPocket" + suffix] = Test {
                    alloc: [runtime_pkg::BitRange { i: 64, n: 62 }, runtime_pkg::BitRange { i: 127, n: 1 }, runtime_pkg::BitRange { i: 128 + 3 * (m as uint), n: PALLOC_CHUNK_PAGES - (128 + 3 * (m as uint)) }],
                    scavenged: [runtime_pkg::BitRange { i: 1, n: 10 }],
                    min: m,
                    max: 3 * m,
                    want: BitRange { i: 128, n: 3 * (m as uint) },
                }
            }
            tests["Max0" + suffix] = Test {
                scavenged: [runtime_pkg::BitRange { i: 0, n: PALLOC_CHUNK_PAGES - (m as uint) }],
                min: m,
                max: 0,
                want: BitRange { i: PALLOC_CHUNK_PAGES - (m as uint), n: m as uint },
            }
            if m <= 8 {
                tests["OneFree"] = Test {
                    alloc: [runtime_pkg::BitRange { i: 0, n: 40 }, runtime_pkg::BitRange { i: 40 + (m as uint), n: PALLOC_CHUNK_PAGES - (40 + (m as uint)) }],
                    min: m,
                    max: PALLOC_CHUNK_PAGES,
                    want: BitRange { i: 40, n: m as uint },
                }
                tests["OneScavenged"] = Test {
                    alloc: [runtime_pkg::BitRange { i: 0, n: 40 }, runtime_pkg::BitRange { i: 40 + (m as uint), n: PALLOC_CHUNK_PAGES - (40 + (m as uint)) }],
                    scavenged: [runtime_pkg::BitRange { i: 40, n: 1 }],
                    min: m,
                    max: PALLOC_CHUNK_PAGES,
                    want: BitRange { i: 0, n: 0 },
                }
            }
            if m > 1 {
                if PALLOC_CHUNK_PAGES >= m * 2 {
                    tests["MaxUnaligned" + suffix] = Test {
                        scavenged: [runtime_pkg::BitRange { i: 0, n: PALLOC_CHUNK_PAGES - ((m * 2 - 1) as uint) }],
                        min: m,
                        max: m - 2,
                        want: BitRange { i: PALLOC_CHUNK_PAGES - (m as uint), n: m as uint },
                    }
                }
                if PALLOC_CHUNK_PAGES >= 512 {
                    let palloc_chunk_pages_1: uint = PALLOC_CHUNK_PAGES
                    tests["SkipSmall" + suffix] = Test {
                        alloc: [runtime_pkg::BitRange { i: 0, n: 64 - (m as uint) }, runtime_pkg::BitRange { i: 64, n: 5 }, runtime_pkg::BitRange { i: 70, n: 11 }, runtime_pkg::BitRange { i: 82, n: palloc_chunk_pages_1 - 82 }],
                        min: m,
                        max: m,
                        want: BitRange { i: 64 - (m as uint), n: m as uint },
                    }
                    tests["SkipMisaligned" + suffix] = Test {
                        alloc: [runtime_pkg::BitRange { i: 0, n: 64 - (m as uint) }, runtime_pkg::BitRange { i: 64, n: 63 }, runtime_pkg::BitRange { i: 127 + (m as uint), n: palloc_chunk_pages_1 - (127 + (m as uint)) }],
                        min: m,
                        max: m,
                        want: BitRange { i: 64 - (m as uint), n: m as uint },
                    }
                }
                tests["MaxLessThan" + suffix] = Test {
                    scavenged: [runtime_pkg::BitRange { i: 0, n: PALLOC_CHUNK_PAGES - (m as uint) }],
                    min: m,
                    max: 1,
                    want: BitRange { i: PALLOC_CHUNK_PAGES - (m as uint), n: m as uint },
                }
            }
            m *= 2
        }
    }
    if phys_huge_page_size > PAGE_SIZE as uintptr {
        let bits = (phys_huge_page_size / (PAGE_SIZE as uintptr)) as uint
        if bits < PALLOC_CHUNK_PAGES {
            tests["PreserveHugePageBottom"] = Test {
                alloc: [runtime_pkg::BitRange { i: bits + 2, n: PALLOC_CHUNK_PAGES - (bits + 2) }],
                min: 1,
                max: 3,
                want: BitRange { i: 0, n: bits + 2 },
            }
            if 3 * bits < PALLOC_CHUNK_PAGES {
                tests["PreserveHugePageMiddle"] = Test {
                    alloc: [runtime_pkg::BitRange { i: 0, n: bits - 10 }, runtime_pkg::BitRange { i: 2 * bits + 10, n: PALLOC_CHUNK_PAGES - (2 * bits + 10) }],
                    min: 1,
                    max: 12,
                    want: BitRange { i: bits, n: bits + 10 },
                }
            }
            tests["PreserveHugePageTop"] = Test {
                alloc: [runtime_pkg::BitRange { i: 0, n: PALLOC_CHUNK_PAGES - bits }],
                min: 1,
                max: 1,
                want: BitRange { i: PALLOC_CHUNK_PAGES - bits, n: bits },
            }
        } else if bits == PALLOC_CHUNK_PAGES {
            tests["PreserveHugePageAll"] = Test { min: 1, max: 1, want: BitRange { i: 0, n: PALLOC_CHUNK_PAGES } }
        } else {
            tests["PreserveHugePageNone"] = Test { min: 1, max: 1, want: BitRange { i: PALLOC_CHUNK_PAGES - 1, n: 1 } }
        }
    }
    for (name, v) in tests {
        t.run(name, function(mutable t: &testing::T) {
            let mutable b = make_palloc_data(v.alloc, v.scavenged)
            let (start, size) = b.find_scavenge_candidate(PALLOC_CHUNK_PAGES - 1, v.min, v.max)
            let got = BitRange { i: start, n: size }
            if not (got.n == 0 and v.want.n == 0) and got != v.want {
                t.fatalf("candidate mismatch: got %v, want %v", got, v.want)
            }
        })
    }
}

// Tests end-to-end scavenging on a pageAlloc.
export function test_page_alloc_scavenge(mutable t: &testing::T) {
    if GOOS == "openbsd" and testing::short() {
        t.skip("skipping because virtual memory is limited; see #36210")
    }
    struct Test {
        request: uintptr,
        expect: uintptr,
    }
    let mutable min_pages = phys_page_size / PAGE_SIZE
    if min_pages < 1 {
        min_pages = 1
    }
    struct Setup {
        before_alloc: {ChunkIdx: [BitRange]},
        before_scav: {ChunkIdx: [BitRange]},
        expect: [Test],
        after_scav: {ChunkIdx: [BitRange]},
    }
    let mutable tests: {string: Setup} = {
        "AllFreeUnscavExhaust": Setup {
            before_alloc: {
                base_chunk_idx: ([runtime_pkg::BitRange])::with_length(0),
                base_chunk_idx + 1: ([runtime_pkg::BitRange])::with_length(0),
                base_chunk_idx + 2: ([runtime_pkg::BitRange])::with_length(0),
            },
            before_scav: {
                base_chunk_idx: ([runtime_pkg::BitRange])::with_length(0),
                base_chunk_idx + 1: ([runtime_pkg::BitRange])::with_length(0),
                base_chunk_idx + 2: ([runtime_pkg::BitRange])::with_length(0),
            },
            expect: [Test { request: ~(0 as uintptr), expect: 3 * PALLOC_CHUNK_PAGES * PAGE_SIZE }],
            after_scav: {
                base_chunk_idx: [runtime_pkg::BitRange { i: 0, n: PALLOC_CHUNK_PAGES }],
                base_chunk_idx + 1: [runtime_pkg::BitRange { i: 0, n: PALLOC_CHUNK_PAGES }],
                base_chunk_idx + 2: [runtime_pkg::BitRange { i: 0, n: PALLOC_CHUNK_PAGES }],
            },
        },
        "NoneFreeUnscavExhaust": Setup {
            before_alloc: {
                base_chunk_idx: [runtime_pkg::BitRange { i: 0, n: PALLOC_CHUNK_PAGES }],
                base_chunk_idx + 1: ([runtime_pkg::BitRange])::with_length(0),
                base_chunk_idx + 2: [runtime_pkg::BitRange { i: 0, n: PALLOC_CHUNK_PAGES }],
            },
            before_scav: {
                base_chunk_idx: ([runtime_pkg::BitRange])::with_length(0),
                base_chunk_idx + 1: [runtime_pkg::BitRange { i: 0, n: PALLOC_CHUNK_PAGES }],
                base_chunk_idx + 2: ([runtime_pkg::BitRange])::with_length(0),
            },
            expect: [Test { request: ~(0 as uintptr), expect: 0 }],
            after_scav: {
                base_chunk_idx: ([runtime_pkg::BitRange])::with_length(0),
                base_chunk_idx + 1: [runtime_pkg::BitRange { i: 0, n: PALLOC_CHUNK_PAGES }],
                base_chunk_idx + 2: ([runtime_pkg::BitRange])::with_length(0),
            },
        },
        "ScavHighestPageFirst": Setup {
            before_alloc: { base_chunk_idx: ([runtime_pkg::BitRange])::with_length(0) },
            before_scav: { base_chunk_idx: [runtime_pkg::BitRange { i: min_pages as uint, n: PALLOC_CHUNK_PAGES - ((2 * min_pages) as uint) }] },
            expect: [Test { request: 1, expect: min_pages * PAGE_SIZE }],
            after_scav: { base_chunk_idx: [runtime_pkg::BitRange { i: min_pages as uint, n: PALLOC_CHUNK_PAGES - (min_pages as uint) }] },
        },
        "ScavMultiple": Setup {
            before_alloc: { base_chunk_idx: ([runtime_pkg::BitRange])::with_length(0) },
            before_scav: { base_chunk_idx: [runtime_pkg::BitRange { i: min_pages as uint, n: PALLOC_CHUNK_PAGES - ((2 * min_pages) as uint) }] },
            expect: [Test { request: min_pages * PAGE_SIZE, expect: min_pages * PAGE_SIZE }, Test { request: min_pages * PAGE_SIZE, expect: min_pages * PAGE_SIZE }],
            after_scav: { base_chunk_idx: [runtime_pkg::BitRange { i: 0, n: PALLOC_CHUNK_PAGES }] },
        },
        "ScavMultiple2": Setup {
            before_alloc: { base_chunk_idx: ([runtime_pkg::BitRange])::with_length(0), base_chunk_idx + 1: ([runtime_pkg::BitRange])::with_length(0) },
            before_scav: { base_chunk_idx: [runtime_pkg::BitRange { i: min_pages as uint, n: PALLOC_CHUNK_PAGES - ((2 * min_pages) as uint) }], base_chunk_idx + 1: [runtime_pkg::BitRange { i: 0, n: PALLOC_CHUNK_PAGES - ((2 * min_pages) as uint) }] },
            expect: [Test { request: 2 * min_pages * PAGE_SIZE, expect: 2 * min_pages * PAGE_SIZE }, Test { request: min_pages * PAGE_SIZE, expect: min_pages * PAGE_SIZE }, Test { request: min_pages * PAGE_SIZE, expect: min_pages * PAGE_SIZE }],
            after_scav: { base_chunk_idx: [runtime_pkg::BitRange { i: 0, n: PALLOC_CHUNK_PAGES }], base_chunk_idx + 1: [runtime_pkg::BitRange { i: 0, n: PALLOC_CHUNK_PAGES }] },
        },
        "ScavDiscontiguous": Setup {
            before_alloc: { base_chunk_idx: ([runtime_pkg::BitRange])::with_length(0), base_chunk_idx + 0xe: ([runtime_pkg::BitRange])::with_length(0) },
            before_scav: { base_chunk_idx: [runtime_pkg::BitRange { i: min_pages as uint, n: PALLOC_CHUNK_PAGES - ((2 * min_pages) as uint) }], base_chunk_idx + 0xe: [runtime_pkg::BitRange { i: (2 * min_pages) as uint, n: PALLOC_CHUNK_PAGES - ((2 * min_pages) as uint) }] },
            expect: [Test { request: 2 * min_pages * PAGE_SIZE, expect: 2 * min_pages * PAGE_SIZE }, Test { request: ~(0 as uintptr), expect: 2 * min_pages * PAGE_SIZE }, Test { request: ~(0 as uintptr), expect: 0 }],
            after_scav: { base_chunk_idx: [runtime_pkg::BitRange { i: 0, n: PALLOC_CHUNK_PAGES }], base_chunk_idx + 0xe: [runtime_pkg::BitRange { i: 0, n: PALLOC_CHUNK_PAGES }] },
        },
    }
    if PAGE_ALLOC64_BIT != 0 and goos::IS_IOS == 0 {
        tests["ScavAllVeryDiscontiguous"] = Setup {
            before_alloc: { base_chunk_idx: ([runtime_pkg::BitRange])::with_length(0), base_chunk_idx + 0x1000: ([runtime_pkg::BitRange])::with_length(0) },
            before_scav: { base_chunk_idx: ([runtime_pkg::BitRange])::with_length(0), base_chunk_idx + 0x1000: ([runtime_pkg::BitRange])::with_length(0) },
            expect: [Test { request: ~(0 as uintptr), expect: 2 * PALLOC_CHUNK_PAGES * PAGE_SIZE }, Test { request: ~(0 as uintptr), expect: 0 }],
            after_scav: { base_chunk_idx: [runtime_pkg::BitRange { i: 0, n: PALLOC_CHUNK_PAGES }], base_chunk_idx + 0x1000: [runtime_pkg::BitRange { i: 0, n: PALLOC_CHUNK_PAGES }] },
        }
    }
    for (name, v) in tests {
        t.run(name, function(mutable t: &testing::T) {
            let mutable b = new_page_alloc(v.before_alloc, v.before_scav)
            defer free_page_alloc(b)
            for (iter, h) in v.expect {
                {
                    let got = b.scavenge(h.request)
                    if got != h.expect {
                        t.fatalf("bad scavenge #%d: want %d, got %d", iter + 1, h.expect, got)
                    }
                }
            }
            let want = new_page_alloc(v.before_alloc, v.after_scav)
            defer free_page_alloc(want)
            check_page_alloc(t, want, b)
        })
    }
}

export function test_scavenger(mutable t: &testing::T) {
    let worked_time = function(bytes: uintptr) -> int64 {
        return (((bytes + 4095) / 4096) as int64) * ((10 * time::MICROSECOND) as int64)
    }
    let total_work = ((64 << 20) - 3 * phys_page_size) as uint64
    let mutable total_slept = atomic::Int64 {}
    let mutable total_worked = atomic::Int64 {}
    let mutable available_work = atomic::Uint64 {}
    let mutable stop_at = atomic::Uint64 {}
    let mutable s: Scavenger = runtime_pkg::Scavenger {}
    s.sleep = function(ns: int64) -> int64 {
        total_slept.add(ns)
        return ns
    }
    s.scavenge = function(mutable bytes: uintptr) -> (uintptr, int64) {
        let avail = available_work.load()
        if bytes as uint64 > avail {
            bytes = avail as uintptr
        }
        let t = worked_time(bytes)
        if bytes != 0 {
            available_work.add(-(bytes as int64))
            total_worked.add(t)
        }
        return (bytes, t)
    }
    s.should_stop = function() -> boolean {
        if available_work.load() <= stop_at.load() {
            return true
        }
        return false
    }
    s.go_max_procs = function() -> int32 {
        return 1
    }
    let verify_scavenger_state = function(mutable t: &testing::T, exp_work: uint64) {
        t.helper()
        {
            let work_done = s.released() as uint64
            if work_done != exp_work {
                t.errorf("want %d bytes of work done, got %d", exp_work, work_done)
            }
        }
        let ideal_fraction = (SCAVENGE_PERCENT as float) / 100.0
        let cpu_fraction = (total_worked.load() as float) / ((total_worked.load() + total_slept.load()) as float)
        if cpu_fraction < ideal_fraction - 0.005 or cpu_fraction > ideal_fraction + 0.005 {
            t.errorf("want %f CPU fraction, got %f", ideal_fraction, cpu_fraction)
        }
    }
    s.start()
    available_work.store(total_work)
    s.wake()
    if not s.block_until_parked(2e9) {
        t.fatal("timed out waiting for scavenger to run to completion")
    }
    verify_scavenger_state(t, total_work)
    s.wake()
    if not s.block_until_parked(2e9) {
        t.fatal("timed out waiting for scavenger to run to completion")
    }
    verify_scavenger_state(t, total_work)
    available_work.store(total_work)
    s.wake()
    if not s.block_until_parked(2e9) {
        t.fatal("timed out waiting for scavenger to run to completion")
    }
    verify_scavenger_state(t, 2 * total_work)
    available_work.store(total_work)
    let stopping_point = ((1 << 20) - 3 * phys_page_size) as uint64
    stop_at.store(stopping_point)
    s.wake()
    if not s.block_until_parked(2e9) {
        t.fatal("timed out waiting for scavenger to run to completion")
    }
    verify_scavenger_state(t, 2 * total_work + (total_work - stopping_point))
    s.stop()
}

export function test_scavenge_index(mutable t: &testing::T) {
    // MarkFunc is a function that makes the address range [base, limit)
    // available for scavenging in a test index.
    type MarkFunc = (uintptr, uintptr) -> unit
    // FindFunc is a function that searches for the next available page
    // to scavenge in the index. It asserts that the page is found in
    // chunk "ci" at page "offset."
    type FindFunc = (ChunkIdx, uint) -> unit
    let setup = function(mutable t: &testing::T, force: boolean) -> (MarkFunc, FindFunc, () -> unit) {
        let mutable mark: MarkFunc = nil
        let mutable find: FindFunc = nil
        let mutable next_gen: () -> unit = nil
        t.helper()
        let mutable si = new_scavenge_index(base_chunk_idx, base_chunk_idx + 64)
        si.alloc_range(page_base(base_chunk_idx, 0), page_base(base_chunk_idx + 64, 0))
        si.next_gen()
        si.free_range(page_base(base_chunk_idx, 0), page_base(base_chunk_idx + 64, 0))
        {
            let mutable ci = base_chunk_idx
            while ci < base_chunk_idx + 64 {
                si.set_empty(ci)
                ci += 1
            }
        }
        si.reset_search_addrs()
        mark = function(base: uintptr, limit: uintptr) {
            t.helper()
            si.alloc_range(base, limit)
            si.free_range(base, limit)
        }
        find = function(want: ChunkIdx, want_offset: uint) {
            t.helper()
            let (got, got_offset) = si.find(force)
            if want != got {
                t.errorf("find: wanted chunk index %d, got %d", want, got)
            }
            if want_offset != got_offset {
                t.errorf("find: wanted page offset %d, got %d", want_offset, got_offset)
            }
            if t.failed() {
                t.fail_now()
            }
            si.set_empty(got)
        }
        next_gen = function() {
            t.helper()
            si.next_gen()
        }
        return (mark, find, next_gen)
    }
    // Each of these test cases calls mark and then find once.
    struct TestCase {
        name: string,
        mark: (MarkFunc) -> unit,
        find: (FindFunc) -> unit,
    }
    let mutable tests: [TestCase] = [TestCase { name: "Uninitialized", mark: function(_: MarkFunc) {
    }, find: function(_: FindFunc) {
    } }, TestCase { name: "OnePage", mark: function(mark: MarkFunc) {
        mark(page_base(base_chunk_idx, 3), page_base(base_chunk_idx, 4))
    }, find: function(find: FindFunc) {
        find(base_chunk_idx, 3)
    } }, TestCase { name: "FirstPage", mark: function(mark: MarkFunc) {
        mark(page_base(base_chunk_idx, 0), page_base(base_chunk_idx, 1))
    }, find: function(find: FindFunc) {
        find(base_chunk_idx, 0)
    } }, TestCase { name: "SeveralPages", mark: function(mark: MarkFunc) {
        mark(page_base(base_chunk_idx, 9), page_base(base_chunk_idx, 14))
    }, find: function(find: FindFunc) {
        find(base_chunk_idx, 13)
    } }, TestCase { name: "WholeChunk", mark: function(mark: MarkFunc) {
        mark(page_base(base_chunk_idx, 0), page_base(base_chunk_idx + 1, 0))
    }, find: function(find: FindFunc) {
        find(base_chunk_idx, PALLOC_CHUNK_PAGES - 1)
    } }, TestCase { name: "LastPage", mark: function(mark: MarkFunc) {
        mark(page_base(base_chunk_idx, PALLOC_CHUNK_PAGES - 1), page_base(base_chunk_idx + 1, 0))
    }, find: function(find: FindFunc) {
        find(base_chunk_idx, PALLOC_CHUNK_PAGES - 1)
    } }, TestCase { name: "SevenChunksOffset", mark: function(mark: MarkFunc) {
        mark(page_base(base_chunk_idx + 6, 11), page_base(base_chunk_idx + 13, 15))
    }, find: function(find: FindFunc) {
        find(base_chunk_idx + 13, 14)
        {
            let mutable i = base_chunk_idx + 12
            while i >= base_chunk_idx + 6 {
                find(i, PALLOC_CHUNK_PAGES - 1)
                i -= 1
            }
        }
    } }, TestCase { name: "ThirtyTwoChunks", mark: function(mark: MarkFunc) {
        mark(page_base(base_chunk_idx, 0), page_base(base_chunk_idx + 32, 0))
    }, find: function(find: FindFunc) {
        {
            let mutable i = base_chunk_idx + 31
            while i >= base_chunk_idx {
                find(i, PALLOC_CHUNK_PAGES - 1)
                i -= 1
            }
        }
    } }, TestCase { name: "ThirtyTwoChunksOffset", mark: function(mark: MarkFunc) {
        mark(page_base(base_chunk_idx + 3, 0), page_base(base_chunk_idx + 35, 0))
    }, find: function(find: FindFunc) {
        {
            let mutable i = base_chunk_idx + 34
            while i >= base_chunk_idx + 3 {
                find(i, PALLOC_CHUNK_PAGES - 1)
                i -= 1
            }
        }
    } }, TestCase { name: "Mark", mark: function(mark: MarkFunc) {
        {
            let mutable i = base_chunk_idx
            while i < base_chunk_idx + 32 {
                mark(page_base(i, 0), page_base(i + 1, 0))
                i += 1
            }
        }
    }, find: function(find: FindFunc) {
        {
            let mutable i = base_chunk_idx + 31
            while i >= base_chunk_idx {
                find(i, PALLOC_CHUNK_PAGES - 1)
                i -= 1
            }
        }
    } }, TestCase { name: "MarkIdempotentOneChunk", mark: function(mark: MarkFunc) {
        mark(page_base(base_chunk_idx, 0), page_base(base_chunk_idx + 1, 0))
        mark(page_base(base_chunk_idx, 0), page_base(base_chunk_idx + 1, 0))
    }, find: function(find: FindFunc) {
        find(base_chunk_idx, PALLOC_CHUNK_PAGES - 1)
    } }, TestCase { name: "MarkIdempotentThirtyTwoChunks", mark: function(mark: MarkFunc) {
        mark(page_base(base_chunk_idx, 0), page_base(base_chunk_idx + 32, 0))
        mark(page_base(base_chunk_idx, 0), page_base(base_chunk_idx + 32, 0))
    }, find: function(find: FindFunc) {
        {
            let mutable i = base_chunk_idx + 31
            while i >= base_chunk_idx {
                find(i, PALLOC_CHUNK_PAGES - 1)
                i -= 1
            }
        }
    } }, TestCase { name: "MarkIdempotentThirtyTwoChunksOffset", mark: function(mark: MarkFunc) {
        mark(page_base(base_chunk_idx + 4, 0), page_base(base_chunk_idx + 31, 0))
        mark(page_base(base_chunk_idx + 5, 0), page_base(base_chunk_idx + 36, 0))
    }, find: function(find: FindFunc) {
        {
            let mutable i = base_chunk_idx + 35
            while i >= base_chunk_idx + 4 {
                find(i, PALLOC_CHUNK_PAGES - 1)
                i -= 1
            }
        }
    } }]
    if PALLOC_CHUNK_PAGES >= 512 {
        tests = tests.appending_all([TestCase { name: "TwoChunks", mark: function(mark: MarkFunc) {
            mark(page_base(base_chunk_idx, 128), page_base(base_chunk_idx + 1, 128))
        }, find: function(find: FindFunc) {
            find(base_chunk_idx + 1, 127)
            find(base_chunk_idx, PALLOC_CHUNK_PAGES - 1)
        } }, TestCase { name: "TwoChunksOffset", mark: function(mark: MarkFunc) {
            mark(page_base(base_chunk_idx + 7, 128), page_base(base_chunk_idx + 8, 129))
        }, find: function(find: FindFunc) {
            find(base_chunk_idx + 8, 128)
            find(base_chunk_idx + 7, PALLOC_CHUNK_PAGES - 1)
        } }])
    }
    for test in tests {
        t.run("Bg/" + test.name, function(t: &testing::T) {
            let (mark, find, next_gen) = setup(t, false)
            test.mark(mark)
            find(0, 0)
            next_gen()
            test.find(find)
            find(0, 0)
        })
        t.run("Force/" + test.name, function(t: &testing::T) {
            let (mark, find, _) = setup(t, true)
            test.mark(mark)
            test.find(find)
            find(0, 0)
        })
    }
    t.run("Bg/MarkInterleaved", function(t: &testing::T) {
        let (mark, find, next_gen) = setup(t, false)
        {
            let mutable i = base_chunk_idx
            while i < base_chunk_idx + 32 {
                mark(page_base(i, 0), page_base(i + 1, 0))
                next_gen()
                find(i, PALLOC_CHUNK_PAGES - 1)
                i += 1
            }
        }
        find(0, 0)
    })
    t.run("Force/MarkInterleaved", function(t: &testing::T) {
        let (mark, find, _) = setup(t, true)
        {
            let mutable i = base_chunk_idx
            while i < base_chunk_idx + 32 {
                mark(page_base(i, 0), page_base(i + 1, 0))
                find(i, PALLOC_CHUNK_PAGES - 1)
                i += 1
            }
        }
        find(0, 0)
    })
}

export function test_scav_chunk_data_pack(mutable t: &testing::T) {
    if PALLOC_CHUNK_PAGES >= 512 {
        if not check_pack_scav_chunk_data(1918237402, 512, 512, 0b11) {
            t.error("failed pack/unpack check for scavChunkData 1")
        }
    }
    if not check_pack_scav_chunk_data(~(0 as uint32), 12, 0, 0b00) {
        t.error("failed pack/unpack check for scavChunkData 2")
    }
}

export function fuzz_pi_controller(mutable f: &testing::F) {
    let is_normal = function(x: float) -> boolean {
        return not math::is_inf(x, 0) and not math::is_nan(x)
    }
    let is_positive = function(x: float) -> boolean {
        return is_normal(x) and x > 0
    }
    f.add(0.3375, 3.2e6, 1e9, 0.001, 1000.0, 0.01)
    f.add(0.9, 4.0, 1000.0, -1000.0, 1000.0, 0.84)
    f.fuzz(function(mutable t: &testing::T, kp: float, ti: float, tt: float, min: float, max: float, set_point: float) {
        if not is_positive(kp) or not is_positive(ti) or not is_positive(tt) {
            return
        }
        if not is_normal(min) or not is_normal(max) or min > max {
            return
        }
        let mutable rs = rand::new(rand::new_source(800))
        let rand_float64 = function() -> float {
            return math::float64frombits(rs.uint64())
        }
        let mutable p = new_pi_controller(kp, ti, tt, min, max)
        let mutable state = 0 as float
        {
            let mutable i = 0
            while i < 100 {
                let input = rand_float64()
                let mutable ok: boolean = false
                (state, ok) = p.next(input, set_point, 1.0)
                if not is_normal(state) {
                    t.fatalf("got NaN or Inf result from controller: %f %v", state, ok)
                }
                i += 1
            }
        }
    })
}

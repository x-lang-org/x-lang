// Copyright 2019 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// X 0.0.2 — src/runtime/mpagealloc_test.x
module runtime_test

import fmt
import internal.goos
import runtime as .
import testing
import runtime as runtime_pkg

function check_page_alloc(mutable t: &testing::T, mutable want: &PageAlloc, mutable got: &PageAlloc) {
    let (want_start, want_end) = want.bounds()
    let (got_start, got_end) = got.bounds()
    if got_start != want_start {
        t.fatalf("start values not equal: got %d, want %d", got_start, want_start)
    }
    if got_end != want_end {
        t.fatalf("end values not equal: got %d, want %d", got_end, want_end)
    }
    {
        let mutable i = got_start
        while i < got_end {
            let mutable gb = got.palloc_data(i)
            let mutable wb = want.palloc_data(i)
            if gb == nil and wb == nil {
                i += 1
                continue
            }
            if (gb == nil and wb != nil) or (gb != nil and wb == nil) {
                t.errorf("chunk %d nilness mismatch", i)
            }
            if not check_palloc_bits(t, gb.palloc_bits(), wb.palloc_bits()) {
                t.logf("in chunk %d (mallocBits)", i)
            }
            if not check_palloc_bits(t, gb.scavenged(), wb.scavenged()) {
                t.logf("in chunk %d (scavenged)", i)
            }
            i += 1
        }
    }
}

export function test_page_alloc_grow(mutable t: &testing::T) {
    if GOOS == "openbsd" and testing::short() {
        t.skip("skipping because virtual memory is limited; see #36210")
    }
    struct Test {
        chunks: [ChunkIdx],
        in_use: [AddrRange],
    }
    let mutable tests: {string: Test} = {
        "One": Test { chunks: [base_chunk_idx], in_use: [make_addr_range(page_base(base_chunk_idx, 0), page_base(base_chunk_idx + 1, 0))] },
        "Contiguous2": Test { chunks: [base_chunk_idx, base_chunk_idx + 1], in_use: [make_addr_range(page_base(base_chunk_idx, 0), page_base(base_chunk_idx + 2, 0))] },
        "Contiguous5": Test { chunks: [base_chunk_idx, base_chunk_idx + 1, base_chunk_idx + 2, base_chunk_idx + 3, base_chunk_idx + 4], in_use: [make_addr_range(page_base(base_chunk_idx, 0), page_base(base_chunk_idx + 5, 0))] },
        "Discontiguous": Test { chunks: [base_chunk_idx, base_chunk_idx + 2, base_chunk_idx + 4], in_use: [make_addr_range(page_base(base_chunk_idx, 0), page_base(base_chunk_idx + 1, 0)), make_addr_range(page_base(base_chunk_idx + 2, 0), page_base(base_chunk_idx + 3, 0)), make_addr_range(page_base(base_chunk_idx + 4, 0), page_base(base_chunk_idx + 5, 0))] },
        "Mixed": Test { chunks: [base_chunk_idx, base_chunk_idx + 1, base_chunk_idx + 2, base_chunk_idx + 4], in_use: [make_addr_range(page_base(base_chunk_idx, 0), page_base(base_chunk_idx + 3, 0)), make_addr_range(page_base(base_chunk_idx + 4, 0), page_base(base_chunk_idx + 5, 0))] },
        "WildlyDiscontiguous": Test { chunks: [base_chunk_idx, base_chunk_idx + 1, base_chunk_idx + 0x10, base_chunk_idx + 0x21], in_use: [make_addr_range(page_base(base_chunk_idx, 0), page_base(base_chunk_idx + 2, 0)), make_addr_range(page_base(base_chunk_idx + 0x10, 0), page_base(base_chunk_idx + 0x11, 0)), make_addr_range(page_base(base_chunk_idx + 0x21, 0), page_base(base_chunk_idx + 0x22, 0))] },
        "ManyDiscontiguous": Test { chunks: [
            base_chunk_idx, base_chunk_idx + 2, base_chunk_idx + 4, base_chunk_idx + 6,
            base_chunk_idx + 8, base_chunk_idx + 10, base_chunk_idx + 12, base_chunk_idx + 14,
            base_chunk_idx + 16, base_chunk_idx + 18, base_chunk_idx + 20, base_chunk_idx + 22,
            base_chunk_idx + 24, base_chunk_idx + 26, base_chunk_idx + 28, base_chunk_idx + 30,
            base_chunk_idx + 32, base_chunk_idx + 34, base_chunk_idx + 36, base_chunk_idx + 38,
            base_chunk_idx + 40, base_chunk_idx + 42, base_chunk_idx + 44, base_chunk_idx + 46,
            base_chunk_idx + 48, base_chunk_idx + 50, base_chunk_idx + 52, base_chunk_idx + 54,
            base_chunk_idx + 56, base_chunk_idx + 58, base_chunk_idx + 60, base_chunk_idx + 62,
            base_chunk_idx + 64
        ], in_use: [
            make_addr_range(page_base(base_chunk_idx, 0), page_base(base_chunk_idx + 1, 0)),
            make_addr_range(page_base(base_chunk_idx + 2, 0), page_base(base_chunk_idx + 3, 0)),
            make_addr_range(page_base(base_chunk_idx + 4, 0), page_base(base_chunk_idx + 5, 0)),
            make_addr_range(page_base(base_chunk_idx + 6, 0), page_base(base_chunk_idx + 7, 0)),
            make_addr_range(page_base(base_chunk_idx + 8, 0), page_base(base_chunk_idx + 9, 0)),
            make_addr_range(page_base(base_chunk_idx + 10, 0), page_base(base_chunk_idx + 11, 0)),
            make_addr_range(page_base(base_chunk_idx + 12, 0), page_base(base_chunk_idx + 13, 0)),
            make_addr_range(page_base(base_chunk_idx + 14, 0), page_base(base_chunk_idx + 15, 0)),
            make_addr_range(page_base(base_chunk_idx + 16, 0), page_base(base_chunk_idx + 17, 0)),
            make_addr_range(page_base(base_chunk_idx + 18, 0), page_base(base_chunk_idx + 19, 0)),
            make_addr_range(page_base(base_chunk_idx + 20, 0), page_base(base_chunk_idx + 21, 0)),
            make_addr_range(page_base(base_chunk_idx + 22, 0), page_base(base_chunk_idx + 23, 0)),
            make_addr_range(page_base(base_chunk_idx + 24, 0), page_base(base_chunk_idx + 25, 0)),
            make_addr_range(page_base(base_chunk_idx + 26, 0), page_base(base_chunk_idx + 27, 0)),
            make_addr_range(page_base(base_chunk_idx + 28, 0), page_base(base_chunk_idx + 29, 0)),
            make_addr_range(page_base(base_chunk_idx + 30, 0), page_base(base_chunk_idx + 31, 0)),
            make_addr_range(page_base(base_chunk_idx + 32, 0), page_base(base_chunk_idx + 33, 0)),
            make_addr_range(page_base(base_chunk_idx + 34, 0), page_base(base_chunk_idx + 35, 0)),
            make_addr_range(page_base(base_chunk_idx + 36, 0), page_base(base_chunk_idx + 37, 0)),
            make_addr_range(page_base(base_chunk_idx + 38, 0), page_base(base_chunk_idx + 39, 0)),
            make_addr_range(page_base(base_chunk_idx + 40, 0), page_base(base_chunk_idx + 41, 0)),
            make_addr_range(page_base(base_chunk_idx + 42, 0), page_base(base_chunk_idx + 43, 0)),
            make_addr_range(page_base(base_chunk_idx + 44, 0), page_base(base_chunk_idx + 45, 0)),
            make_addr_range(page_base(base_chunk_idx + 46, 0), page_base(base_chunk_idx + 47, 0)),
            make_addr_range(page_base(base_chunk_idx + 48, 0), page_base(base_chunk_idx + 49, 0)),
            make_addr_range(page_base(base_chunk_idx + 50, 0), page_base(base_chunk_idx + 51, 0)),
            make_addr_range(page_base(base_chunk_idx + 52, 0), page_base(base_chunk_idx + 53, 0)),
            make_addr_range(page_base(base_chunk_idx + 54, 0), page_base(base_chunk_idx + 55, 0)),
            make_addr_range(page_base(base_chunk_idx + 56, 0), page_base(base_chunk_idx + 57, 0)),
            make_addr_range(page_base(base_chunk_idx + 58, 0), page_base(base_chunk_idx + 59, 0)),
            make_addr_range(page_base(base_chunk_idx + 60, 0), page_base(base_chunk_idx + 61, 0)),
            make_addr_range(page_base(base_chunk_idx + 62, 0), page_base(base_chunk_idx + 63, 0)),
            make_addr_range(page_base(base_chunk_idx + 64, 0), page_base(base_chunk_idx + 65, 0))
        ] },
    }
    if PAGE_ALLOC64_BIT != 0 and goos::IS_IOS == 0 {
        tests["ExtremelyDiscontiguous"] = Test { chunks: [base_chunk_idx, base_chunk_idx + 0x100000], in_use: [make_addr_range(page_base(base_chunk_idx, 0), page_base(base_chunk_idx + 1, 0)), make_addr_range(page_base(base_chunk_idx + 0x100000, 0), page_base(base_chunk_idx + 0x100001, 0))] }
    }
    for (name, v) in tests {
        t.run(name, function(mutable t: &testing::T) {
            let mutable x = ({ChunkIdx: [BitRange]})::new()
            for c in v.chunks {
                x[c] = ([BitRange])::with_length(0)
            }
            let mutable b = new_page_alloc(x, nil)
            defer free_page_alloc(b)
            let got = b.in_use()
            let want = v.in_use
            if got.length() != want.length() {
                t.fail()
            } else {
                for i in 0..<want.length() {
                    if not want[i].equals(got[i]) {
                        t.fail()
                        break
                    }
                }
            }
            if t.failed() {
                t.logf("found inUse mismatch")
                t.logf("got:")
                for (i, r) in got {
                    t.logf("\t#%d [0x%x, 0x%x)", i, r.base(), r.limit())
                }
                t.logf("want:")
                for (i, r) in want {
                    t.logf("\t#%d [0x%x, 0x%x)", i, r.base(), r.limit())
                }
            }
        })
    }
}

export function test_page_alloc_alloc(mutable t: &testing::T) {
    if GOOS == "openbsd" and testing::short() {
        t.skip("skipping because virtual memory is limited; see #36210")
    }
    struct Hit {
        npages: uintptr,
        base: uintptr,
        scav: uintptr,
    }
    struct Test {
        scav: {ChunkIdx: [BitRange]},
        before: {ChunkIdx: [BitRange]},
        after: {ChunkIdx: [BitRange]},
        hits: [Hit],
    }
    let mutable tests: {string: Test} = {
        "AllFree1": Test {
            before: { base_chunk_idx: ([runtime_pkg::BitRange])::with_length(0) },
            scav: { base_chunk_idx: [runtime_pkg::BitRange { i: 0, n: 1 }, runtime_pkg::BitRange { i: 2, n: 2 }] },
            hits: [
                Hit { npages: 1, base: page_base(base_chunk_idx, 0), scav: PAGE_SIZE },
                Hit { npages: 1, base: page_base(base_chunk_idx, 1), scav: 0 },
                Hit { npages: 1, base: page_base(base_chunk_idx, 2), scav: PAGE_SIZE },
                Hit { npages: 1, base: page_base(base_chunk_idx, 3), scav: PAGE_SIZE },
                Hit { npages: 1, base: page_base(base_chunk_idx, 4), scav: 0 }
            ],
            after: { base_chunk_idx: [runtime_pkg::BitRange { i: 0, n: 5 }] },
        },
        "ManyArena1": Test {
            before: {
                base_chunk_idx: [runtime_pkg::BitRange { i: 0, n: PALLOC_CHUNK_PAGES }],
                base_chunk_idx + 1: [runtime_pkg::BitRange { i: 0, n: PALLOC_CHUNK_PAGES }],
                base_chunk_idx + 2: [runtime_pkg::BitRange { i: 0, n: PALLOC_CHUNK_PAGES - 1 }],
            },
            scav: {
                base_chunk_idx: [runtime_pkg::BitRange { i: 0, n: PALLOC_CHUNK_PAGES }],
                base_chunk_idx + 1: [runtime_pkg::BitRange { i: 0, n: PALLOC_CHUNK_PAGES }],
                base_chunk_idx + 2: [runtime_pkg::BitRange { i: 0, n: PALLOC_CHUNK_PAGES }],
            },
            hits: [Hit { npages: 1, base: page_base(base_chunk_idx + 2, PALLOC_CHUNK_PAGES - 1), scav: PAGE_SIZE }],
            after: {
                base_chunk_idx: [runtime_pkg::BitRange { i: 0, n: PALLOC_CHUNK_PAGES }],
                base_chunk_idx + 1: [runtime_pkg::BitRange { i: 0, n: PALLOC_CHUNK_PAGES }],
                base_chunk_idx + 2: [runtime_pkg::BitRange { i: 0, n: PALLOC_CHUNK_PAGES }],
            },
        },
        "NotContiguous1": Test {
            before: { base_chunk_idx: [runtime_pkg::BitRange { i: 0, n: PALLOC_CHUNK_PAGES }], base_chunk_idx + 0xff: [runtime_pkg::BitRange { i: 0, n: 0 }] },
            scav: { base_chunk_idx: [runtime_pkg::BitRange { i: 0, n: PALLOC_CHUNK_PAGES }], base_chunk_idx + 0xff: [runtime_pkg::BitRange { i: 0, n: PALLOC_CHUNK_PAGES }] },
            hits: [Hit { npages: 1, base: page_base(base_chunk_idx + 0xff, 0), scav: PAGE_SIZE }],
            after: { base_chunk_idx: [runtime_pkg::BitRange { i: 0, n: PALLOC_CHUNK_PAGES }], base_chunk_idx + 0xff: [runtime_pkg::BitRange { i: 0, n: 1 }] },
        },
        "AllFree2": Test {
            before: { base_chunk_idx: ([runtime_pkg::BitRange])::with_length(0) },
            scav: { base_chunk_idx: [runtime_pkg::BitRange { i: 0, n: 3 }, runtime_pkg::BitRange { i: 7, n: 1 }] },
            hits: [
                Hit { npages: 2, base: page_base(base_chunk_idx, 0), scav: 2 * PAGE_SIZE },
                Hit { npages: 2, base: page_base(base_chunk_idx, 2), scav: PAGE_SIZE },
                Hit { npages: 2, base: page_base(base_chunk_idx, 4), scav: 0 },
                Hit { npages: 2, base: page_base(base_chunk_idx, 6), scav: PAGE_SIZE },
                Hit { npages: 2, base: page_base(base_chunk_idx, 8), scav: 0 }
            ],
            after: { base_chunk_idx: [runtime_pkg::BitRange { i: 0, n: 10 }] },
        },
        "Straddle2": Test {
            before: { base_chunk_idx: [runtime_pkg::BitRange { i: 0, n: PALLOC_CHUNK_PAGES - 1 }], base_chunk_idx + 1: [runtime_pkg::BitRange { i: 1, n: PALLOC_CHUNK_PAGES - 1 }] },
            scav: { base_chunk_idx: [runtime_pkg::BitRange { i: PALLOC_CHUNK_PAGES - 1, n: 1 }], base_chunk_idx + 1: ([runtime_pkg::BitRange])::with_length(0) },
            hits: [Hit { npages: 2, base: page_base(base_chunk_idx, PALLOC_CHUNK_PAGES - 1), scav: PAGE_SIZE }],
            after: { base_chunk_idx: [runtime_pkg::BitRange { i: 0, n: PALLOC_CHUNK_PAGES }], base_chunk_idx + 1: [runtime_pkg::BitRange { i: 0, n: PALLOC_CHUNK_PAGES }] },
        },
        "AllFree5": Test {
            before: { base_chunk_idx: ([runtime_pkg::BitRange])::with_length(0) },
            scav: { base_chunk_idx: [runtime_pkg::BitRange { i: 0, n: 8 }, runtime_pkg::BitRange { i: 9, n: 1 }, runtime_pkg::BitRange { i: 17, n: 5 }] },
            hits: [
                Hit { npages: 5, base: page_base(base_chunk_idx, 0), scav: 5 * PAGE_SIZE },
                Hit { npages: 5, base: page_base(base_chunk_idx, 5), scav: 4 * PAGE_SIZE },
                Hit { npages: 5, base: page_base(base_chunk_idx, 10), scav: 0 },
                Hit { npages: 5, base: page_base(base_chunk_idx, 15), scav: 3 * PAGE_SIZE },
                Hit { npages: 5, base: page_base(base_chunk_idx, 20), scav: 2 * PAGE_SIZE }
            ],
            after: { base_chunk_idx: [runtime_pkg::BitRange { i: 0, n: 25 }] },
        },
        "ExhaustPallocChunkPages-3": Test {
            before: { base_chunk_idx: ([runtime_pkg::BitRange])::with_length(0) },
            scav: { base_chunk_idx: [runtime_pkg::BitRange { i: 10, n: 1 }] },
            hits: [
                Hit { npages: PALLOC_CHUNK_PAGES - 3, base: page_base(base_chunk_idx, 0), scav: PAGE_SIZE },
                Hit { npages: PALLOC_CHUNK_PAGES - 3, base: 0, scav: 0 },
                Hit { npages: 1, base: page_base(base_chunk_idx, PALLOC_CHUNK_PAGES - 3), scav: 0 },
                Hit { npages: 2, base: page_base(base_chunk_idx, PALLOC_CHUNK_PAGES - 2), scav: 0 },
                Hit { npages: 1, base: 0, scav: 0 },
                Hit { npages: PALLOC_CHUNK_PAGES - 3, base: 0, scav: 0 }
            ],
            after: { base_chunk_idx: [runtime_pkg::BitRange { i: 0, n: PALLOC_CHUNK_PAGES }] },
        },
        "AllFreePallocChunkPages": Test {
            before: { base_chunk_idx: ([runtime_pkg::BitRange])::with_length(0) },
            scav: { base_chunk_idx: [runtime_pkg::BitRange { i: 0, n: 1 }, runtime_pkg::BitRange { i: PALLOC_CHUNK_PAGES - 1, n: 1 }] },
            hits: [Hit { npages: PALLOC_CHUNK_PAGES, base: page_base(base_chunk_idx, 0), scav: 2 * PAGE_SIZE }, Hit { npages: PALLOC_CHUNK_PAGES, base: 0, scav: 0 }, Hit { npages: 1, base: 0, scav: 0 }],
            after: { base_chunk_idx: [runtime_pkg::BitRange { i: 0, n: PALLOC_CHUNK_PAGES }] },
        },
        "StraddlePallocChunkPages+1": Test {
            before: { base_chunk_idx: [runtime_pkg::BitRange { i: 0, n: PALLOC_CHUNK_PAGES / 2 }], base_chunk_idx + 1: ([runtime_pkg::BitRange])::with_length(0) },
            scav: { base_chunk_idx: [runtime_pkg::BitRange { i: 0, n: PALLOC_CHUNK_PAGES }], base_chunk_idx + 1: [runtime_pkg::BitRange { i: 0, n: PALLOC_CHUNK_PAGES }] },
            hits: [Hit { npages: PALLOC_CHUNK_PAGES + 1, base: page_base(base_chunk_idx, PALLOC_CHUNK_PAGES / 2), scav: (PALLOC_CHUNK_PAGES + 1) * PAGE_SIZE }, Hit { npages: PALLOC_CHUNK_PAGES, base: 0, scav: 0 }, Hit { npages: 1, base: page_base(base_chunk_idx + 1, PALLOC_CHUNK_PAGES / 2 + 1), scav: PAGE_SIZE }],
            after: { base_chunk_idx: [runtime_pkg::BitRange { i: 0, n: PALLOC_CHUNK_PAGES }], base_chunk_idx + 1: [runtime_pkg::BitRange { i: 0, n: PALLOC_CHUNK_PAGES / 2 + 2 }] },
        },
        "AllFreePallocChunkPages*2": Test {
            before: { base_chunk_idx: ([runtime_pkg::BitRange])::with_length(0), base_chunk_idx + 1: ([runtime_pkg::BitRange])::with_length(0) },
            scav: { base_chunk_idx: ([runtime_pkg::BitRange])::with_length(0), base_chunk_idx + 1: ([runtime_pkg::BitRange])::with_length(0) },
            hits: [Hit { npages: PALLOC_CHUNK_PAGES * 2, base: page_base(base_chunk_idx, 0), scav: 0 }, Hit { npages: PALLOC_CHUNK_PAGES * 2, base: 0, scav: 0 }, Hit { npages: 1, base: 0, scav: 0 }],
            after: { base_chunk_idx: [runtime_pkg::BitRange { i: 0, n: PALLOC_CHUNK_PAGES }], base_chunk_idx + 1: [runtime_pkg::BitRange { i: 0, n: PALLOC_CHUNK_PAGES }] },
        },
        "NotContiguousPallocChunkPages*2": Test {
            before: {
                base_chunk_idx: ([runtime_pkg::BitRange])::with_length(0),
                base_chunk_idx + 0x40: ([runtime_pkg::BitRange])::with_length(0),
                base_chunk_idx + 0x41: ([runtime_pkg::BitRange])::with_length(0),
            },
            scav: {
                base_chunk_idx: [runtime_pkg::BitRange { i: 0, n: PALLOC_CHUNK_PAGES }],
                base_chunk_idx + 0x40: ([runtime_pkg::BitRange])::with_length(0),
                base_chunk_idx + 0x41: ([runtime_pkg::BitRange])::with_length(0),
            },
            hits: [Hit { npages: PALLOC_CHUNK_PAGES * 2, base: page_base(base_chunk_idx + 0x40, 0), scav: 0 }, Hit { npages: 21, base: page_base(base_chunk_idx, 0), scav: 21 * PAGE_SIZE }, Hit { npages: 1, base: page_base(base_chunk_idx, 21), scav: PAGE_SIZE }],
            after: {
                base_chunk_idx: [runtime_pkg::BitRange { i: 0, n: 22 }],
                base_chunk_idx + 0x40: [runtime_pkg::BitRange { i: 0, n: PALLOC_CHUNK_PAGES }],
                base_chunk_idx + 0x41: [runtime_pkg::BitRange { i: 0, n: PALLOC_CHUNK_PAGES }],
            },
        },
        "StraddlePallocChunkPages*5/4": Test {
            before: {
                base_chunk_idx: [runtime_pkg::BitRange { i: 0, n: PALLOC_CHUNK_PAGES }],
                base_chunk_idx + 1: [runtime_pkg::BitRange { i: 0, n: PALLOC_CHUNK_PAGES * 3 / 4 }],
                base_chunk_idx + 2: [runtime_pkg::BitRange { i: 0, n: PALLOC_CHUNK_PAGES * 3 / 4 }],
                base_chunk_idx + 3: [runtime_pkg::BitRange { i: 0, n: 0 }],
            },
            scav: {
                base_chunk_idx: [runtime_pkg::BitRange { i: 0, n: PALLOC_CHUNK_PAGES }],
                base_chunk_idx + 1: [runtime_pkg::BitRange { i: PALLOC_CHUNK_PAGES / 2, n: PALLOC_CHUNK_PAGES / 4 + 1 }],
                base_chunk_idx + 2: [runtime_pkg::BitRange { i: PALLOC_CHUNK_PAGES / 3, n: 1 }],
                base_chunk_idx + 3: [runtime_pkg::BitRange { i: PALLOC_CHUNK_PAGES * 2 / 3, n: 1 }],
            },
            hits: [Hit { npages: PALLOC_CHUNK_PAGES * 5 / 4, base: page_base(base_chunk_idx + 2, PALLOC_CHUNK_PAGES * 3 / 4), scav: PAGE_SIZE }, Hit { npages: PALLOC_CHUNK_PAGES * 5 / 4, base: 0, scav: 0 }, Hit { npages: 1, base: page_base(base_chunk_idx + 1, PALLOC_CHUNK_PAGES * 3 / 4), scav: PAGE_SIZE }],
            after: {
                base_chunk_idx: [runtime_pkg::BitRange { i: 0, n: PALLOC_CHUNK_PAGES }],
                base_chunk_idx + 1: [runtime_pkg::BitRange { i: 0, n: PALLOC_CHUNK_PAGES * 3 / 4 + 1 }],
                base_chunk_idx + 2: [runtime_pkg::BitRange { i: 0, n: PALLOC_CHUNK_PAGES }],
                base_chunk_idx + 3: [runtime_pkg::BitRange { i: 0, n: PALLOC_CHUNK_PAGES }],
            },
        },
    }
    if PALLOC_CHUNK_PAGES >= 512 {
        tests["AllFree64"] = Test {
            before: { base_chunk_idx: ([runtime_pkg::BitRange])::with_length(0) },
            scav: { base_chunk_idx: [runtime_pkg::BitRange { i: 21, n: 1 }, runtime_pkg::BitRange { i: 63, n: 65 }] },
            hits: [Hit { npages: 64, base: page_base(base_chunk_idx, 0), scav: 2 * PAGE_SIZE }, Hit { npages: 64, base: page_base(base_chunk_idx, 64), scav: 64 * PAGE_SIZE }, Hit { npages: 64, base: page_base(base_chunk_idx, 128), scav: 0 }],
            after: { base_chunk_idx: [runtime_pkg::BitRange { i: 0, n: 192 }] },
        }
        tests["AllFree65"] = Test {
            before: { base_chunk_idx: ([runtime_pkg::BitRange])::with_length(0) },
            scav: { base_chunk_idx: [runtime_pkg::BitRange { i: 129, n: 1 }] },
            hits: [Hit { npages: 65, base: page_base(base_chunk_idx, 0), scav: 0 }, Hit { npages: 65, base: page_base(base_chunk_idx, 65), scav: PAGE_SIZE }, Hit { npages: 65, base: page_base(base_chunk_idx, 130), scav: 0 }],
            after: { base_chunk_idx: [runtime_pkg::BitRange { i: 0, n: 195 }] },
        }
        tests["StraddlePallocChunkPages"] = Test {
            before: { base_chunk_idx: [runtime_pkg::BitRange { i: 0, n: PALLOC_CHUNK_PAGES / 2 }], base_chunk_idx + 1: [runtime_pkg::BitRange { i: PALLOC_CHUNK_PAGES / 2, n: PALLOC_CHUNK_PAGES / 2 }] },
            scav: { base_chunk_idx: ([runtime_pkg::BitRange])::with_length(0), base_chunk_idx + 1: [runtime_pkg::BitRange { i: 3, n: 100 }] },
            hits: [Hit { npages: PALLOC_CHUNK_PAGES, base: page_base(base_chunk_idx, PALLOC_CHUNK_PAGES / 2), scav: 100 * PAGE_SIZE }, Hit { npages: PALLOC_CHUNK_PAGES, base: 0, scav: 0 }, Hit { npages: 1, base: 0, scav: 0 }],
            after: { base_chunk_idx: [runtime_pkg::BitRange { i: 0, n: PALLOC_CHUNK_PAGES }], base_chunk_idx + 1: [runtime_pkg::BitRange { i: 0, n: PALLOC_CHUNK_PAGES }] },
        }
        tests["AllFreePallocChunkPages*7+5"] = Test {
            before: {
                base_chunk_idx: ([runtime_pkg::BitRange])::with_length(0),
                base_chunk_idx + 1: ([runtime_pkg::BitRange])::with_length(0),
                base_chunk_idx + 2: ([runtime_pkg::BitRange])::with_length(0),
                base_chunk_idx + 3: ([runtime_pkg::BitRange])::with_length(0),
                base_chunk_idx + 4: ([runtime_pkg::BitRange])::with_length(0),
                base_chunk_idx + 5: ([runtime_pkg::BitRange])::with_length(0),
                base_chunk_idx + 6: ([runtime_pkg::BitRange])::with_length(0),
                base_chunk_idx + 7: ([runtime_pkg::BitRange])::with_length(0),
            },
            scav: {
                base_chunk_idx: [runtime_pkg::BitRange { i: 50, n: 1 }],
                base_chunk_idx + 1: [runtime_pkg::BitRange { i: 31, n: 1 }],
                base_chunk_idx + 2: [runtime_pkg::BitRange { i: 7, n: 1 }],
                base_chunk_idx + 3: [runtime_pkg::BitRange { i: 200, n: 1 }],
                base_chunk_idx + 4: [runtime_pkg::BitRange { i: 3, n: 1 }],
                base_chunk_idx + 5: [runtime_pkg::BitRange { i: 51, n: 1 }],
                base_chunk_idx + 6: [runtime_pkg::BitRange { i: 20, n: 1 }],
                base_chunk_idx + 7: [runtime_pkg::BitRange { i: 1, n: 1 }],
            },
            hits: [Hit { npages: PALLOC_CHUNK_PAGES * 7 + 5, base: page_base(base_chunk_idx, 0), scav: 8 * PAGE_SIZE }, Hit { npages: PALLOC_CHUNK_PAGES * 7 + 5, base: 0, scav: 0 }, Hit { npages: 1, base: page_base(base_chunk_idx + 7, 5), scav: 0 }],
            after: {
                base_chunk_idx: [runtime_pkg::BitRange { i: 0, n: PALLOC_CHUNK_PAGES }],
                base_chunk_idx + 1: [runtime_pkg::BitRange { i: 0, n: PALLOC_CHUNK_PAGES }],
                base_chunk_idx + 2: [runtime_pkg::BitRange { i: 0, n: PALLOC_CHUNK_PAGES }],
                base_chunk_idx + 3: [runtime_pkg::BitRange { i: 0, n: PALLOC_CHUNK_PAGES }],
                base_chunk_idx + 4: [runtime_pkg::BitRange { i: 0, n: PALLOC_CHUNK_PAGES }],
                base_chunk_idx + 5: [runtime_pkg::BitRange { i: 0, n: PALLOC_CHUNK_PAGES }],
                base_chunk_idx + 6: [runtime_pkg::BitRange { i: 0, n: PALLOC_CHUNK_PAGES }],
                base_chunk_idx + 7: [runtime_pkg::BitRange { i: 0, n: 6 }],
            },
        }
        tests["StraddlePallocChunkPages*2"] = Test {
            before: {
                base_chunk_idx: [runtime_pkg::BitRange { i: 0, n: PALLOC_CHUNK_PAGES / 2 }],
                base_chunk_idx + 1: ([runtime_pkg::BitRange])::with_length(0),
                base_chunk_idx + 2: [runtime_pkg::BitRange { i: PALLOC_CHUNK_PAGES / 2, n: PALLOC_CHUNK_PAGES / 2 }],
            },
            scav: {
                base_chunk_idx: [runtime_pkg::BitRange { i: 0, n: 7 }],
                base_chunk_idx + 1: [runtime_pkg::BitRange { i: 3, n: 5 }, runtime_pkg::BitRange { i: 121, n: 10 }],
                base_chunk_idx + 2: [runtime_pkg::BitRange { i: PALLOC_CHUNK_PAGES / 2 + 12, n: 2 }],
            },
            hits: [Hit { npages: PALLOC_CHUNK_PAGES * 2, base: page_base(base_chunk_idx, PALLOC_CHUNK_PAGES / 2), scav: 15 * PAGE_SIZE }, Hit { npages: PALLOC_CHUNK_PAGES * 2, base: 0, scav: 0 }, Hit { npages: 1, base: 0, scav: 0 }],
            after: {
                base_chunk_idx: [runtime_pkg::BitRange { i: 0, n: PALLOC_CHUNK_PAGES }],
                base_chunk_idx + 1: [runtime_pkg::BitRange { i: 0, n: PALLOC_CHUNK_PAGES }],
                base_chunk_idx + 2: [runtime_pkg::BitRange { i: 0, n: PALLOC_CHUNK_PAGES }],
            },
        }
    }
    if PAGE_ALLOC64_BIT != 0 and goos::IS_IOS == 0 {
        const CHUNK_IDX_BIG_JUMP = 0x100000
        let sums_per_phys_page = (phys_page_size / PALLOC_SUM_BYTES) as ChunkIdx
        let base_chunk_idx_1 = base_chunk_idx & ~(sums_per_phys_page - 1)
        tests["DiscontiguousMappedSumBoundary"] = Test {
            before: { base_chunk_idx_1 + sums_per_phys_page - 1: ([runtime_pkg::BitRange])::with_length(0), base_chunk_idx_1 + CHUNK_IDX_BIG_JUMP: ([runtime_pkg::BitRange])::with_length(0) },
            scav: { base_chunk_idx_1 + sums_per_phys_page - 1: ([runtime_pkg::BitRange])::with_length(0), base_chunk_idx_1 + CHUNK_IDX_BIG_JUMP: ([runtime_pkg::BitRange])::with_length(0) },
            hits: [
                Hit { npages: PALLOC_CHUNK_PAGES - 1, base: page_base(base_chunk_idx_1 + sums_per_phys_page - 1, 0), scav: 0 },
                Hit { npages: 1, base: page_base(base_chunk_idx_1 + sums_per_phys_page - 1, PALLOC_CHUNK_PAGES - 1), scav: 0 },
                Hit { npages: 1, base: page_base(base_chunk_idx_1 + CHUNK_IDX_BIG_JUMP, 0), scav: 0 },
                Hit { npages: PALLOC_CHUNK_PAGES - 1, base: page_base(base_chunk_idx_1 + CHUNK_IDX_BIG_JUMP, 1), scav: 0 },
                Hit { npages: 1, base: 0, scav: 0 }
            ],
            after: { base_chunk_idx_1 + sums_per_phys_page - 1: [runtime_pkg::BitRange { i: 0, n: PALLOC_CHUNK_PAGES }], base_chunk_idx_1 + CHUNK_IDX_BIG_JUMP: [runtime_pkg::BitRange { i: 0, n: PALLOC_CHUNK_PAGES }] },
        }
        // Test to check for issue #40191. Essentially, the candidate searchAddr
        // discovered by find may not point to mapped memory, so we need to handle
        // that explicitly.
        // chunkIdxSmallOffset is an offset intended to be used within chunkIdxBigJump.
        // It is far enough within chunkIdxBigJump that the summaries at the beginning
        // of an address range the size of chunkIdxBigJump will not be mapped in.
        const CHUNK_IDX_SMALL_OFFSET = 0x503
        tests["DiscontiguousBadSearchAddr"] = Test {
            before: {
                base_chunk_idx + CHUNK_IDX_BIG_JUMP * 0: [runtime_pkg::BitRange { i: 0, n: PALLOC_CHUNK_PAGES - 1 }],
                base_chunk_idx + CHUNK_IDX_BIG_JUMP * 1 + CHUNK_IDX_SMALL_OFFSET: [runtime_pkg::BitRange { i: 0, n: PALLOC_CHUNK_PAGES - 10 }, runtime_pkg::BitRange { i: PALLOC_CHUNK_PAGES - 1, n: 1 }],
                base_chunk_idx + CHUNK_IDX_BIG_JUMP * 2: ([runtime_pkg::BitRange])::with_length(0),
            },
            scav: {
                base_chunk_idx + CHUNK_IDX_BIG_JUMP * 0: ([runtime_pkg::BitRange])::with_length(0),
                base_chunk_idx + CHUNK_IDX_BIG_JUMP * 1 + CHUNK_IDX_SMALL_OFFSET: ([runtime_pkg::BitRange])::with_length(0),
                base_chunk_idx + CHUNK_IDX_BIG_JUMP * 2: ([runtime_pkg::BitRange])::with_length(0),
            },
            hits: [Hit { npages: 1, base: page_base(base_chunk_idx, PALLOC_CHUNK_PAGES - 1), scav: 0 }, Hit { npages: 100, base: page_base(base_chunk_idx_1 + CHUNK_IDX_BIG_JUMP * 2, 0), scav: 0 }, Hit { npages: 9, base: page_base(base_chunk_idx_1 + CHUNK_IDX_BIG_JUMP * 1 + CHUNK_IDX_SMALL_OFFSET, PALLOC_CHUNK_PAGES - 10), scav: 0 }],
            after: {
                base_chunk_idx + CHUNK_IDX_BIG_JUMP * 0: [runtime_pkg::BitRange { i: 0, n: PALLOC_CHUNK_PAGES }],
                base_chunk_idx + CHUNK_IDX_BIG_JUMP * 1 + CHUNK_IDX_SMALL_OFFSET: [runtime_pkg::BitRange { i: 0, n: PALLOC_CHUNK_PAGES }],
                base_chunk_idx + CHUNK_IDX_BIG_JUMP * 2: [runtime_pkg::BitRange { i: 0, n: 100 }],
            },
        }
    }
    for (name, v) in tests {
        t.run(name, function(mutable t: &testing::T) {
            let mutable b = new_page_alloc(v.before, v.scav)
            defer free_page_alloc(b)
            for (iter, i) in v.hits {
                let (a, s) = b.alloc(i.npages)
                if a != i.base {
                    t.fatalf("bad alloc #%d: want base 0x%x, got 0x%x", iter + 1, i.base, a)
                }
                if s != i.scav {
                    t.fatalf("bad alloc #%d: want scav %d, got %d", iter + 1, i.scav, s)
                }
            }
            let want = new_page_alloc(v.after, v.scav)
            defer free_page_alloc(want)
            check_page_alloc(t, want, b)
        })
    }
}

export function test_page_alloc_exhaust(mutable t: &testing::T) {
    if GOOS == "openbsd" and testing::short() {
        t.skip("skipping because virtual memory is limited; see #36210")
    }
    for npages in (([uintptr]) { 1, 2, 3, 4, 5, 8, 16, 64, 1024, 1025, 2048, 2049 }) {
        t.run(fmt::sprintf("%d", npages), function(mutable t: &testing::T) {
            let mutable b_desc = ({ChunkIdx: [BitRange]})::new()
            {
                let mutable i = 0 as ChunkIdx
                while i < 4 {
                    b_desc[base_chunk_idx + i] = ([BitRange])::with_length(0)
                    i += 1
                }
            }
            let mutable b = new_page_alloc(b_desc, nil)
            defer free_page_alloc(b)
            let n_alloc = PALLOC_CHUNK_PAGES * 4 / (npages as integer)
            {
                let mutable i = 0
                while i < n_alloc {
                    let addr = page_base(base_chunk_idx, (i as uint) * (npages as uint))
                    {
                        let (a, _) = b.alloc(npages)
                        if a != addr {
                            t.fatalf("bad alloc #%d: want 0x%x, got 0x%x", i + 1, addr, a)
                        }
                    }
                    i += 1
                }
            }
            {
                let (a, _) = b.alloc(npages)
                if a != 0 {
                    t.fatalf("bad alloc #%d: want 0, got 0x%x", n_alloc, a)
                }
            }
            let mutable alloc_pages = n_alloc * (npages as integer)
            let mutable want_desc = ({ChunkIdx: [BitRange]})::new()
            {
                let mutable i = 0 as ChunkIdx
                while i < 4 {
                    if alloc_pages >= PALLOC_CHUNK_PAGES {
                        want_desc[base_chunk_idx + i] = [runtime_pkg::BitRange { i: 0, n: PALLOC_CHUNK_PAGES }]
                        alloc_pages -= PALLOC_CHUNK_PAGES
                    } else if alloc_pages > 0 {
                        want_desc[base_chunk_idx + i] = [runtime_pkg::BitRange { i: 0, n: alloc_pages as uint }]
                        alloc_pages = 0
                    } else {
                        want_desc[base_chunk_idx + i] = ([BitRange])::with_length(0)
                    }
                    i += 1
                }
            }
            let want = new_page_alloc(want_desc, nil)
            defer free_page_alloc(want)
            check_page_alloc(t, want, b)
        })
    }
}

export function test_page_alloc_free(mutable t: &testing::T) {
    if GOOS == "openbsd" and testing::short() {
        t.skip("skipping because virtual memory is limited; see #36210")
    }
    struct Test {
        before: {ChunkIdx: [BitRange]},
        after: {ChunkIdx: [BitRange]},
        npages: uintptr,
        frees: [uintptr],
    }
    let mutable tests: {string: Test} = {
        "Free1": Test {
            npages: 1,
            before: { base_chunk_idx: [runtime_pkg::BitRange { i: 0, n: PALLOC_CHUNK_PAGES }] },
            frees: [
                page_base(base_chunk_idx, 0), page_base(base_chunk_idx, 1), page_base(base_chunk_idx, 2),
                page_base(base_chunk_idx, 3), page_base(base_chunk_idx, 4)
            ],
            after: { base_chunk_idx: [runtime_pkg::BitRange { i: 5, n: PALLOC_CHUNK_PAGES - 5 }] },
        },
        "ManyArena1": Test {
            npages: 1,
            before: {
                base_chunk_idx: [runtime_pkg::BitRange { i: 0, n: PALLOC_CHUNK_PAGES }],
                base_chunk_idx + 1: [runtime_pkg::BitRange { i: 0, n: PALLOC_CHUNK_PAGES }],
                base_chunk_idx + 2: [runtime_pkg::BitRange { i: 0, n: PALLOC_CHUNK_PAGES }],
            },
            frees: [page_base(base_chunk_idx, PALLOC_CHUNK_PAGES / 2), page_base(base_chunk_idx + 1, 0), page_base(base_chunk_idx + 2, PALLOC_CHUNK_PAGES - 1)],
            after: {
                base_chunk_idx: [runtime_pkg::BitRange { i: 0, n: PALLOC_CHUNK_PAGES / 2 }, runtime_pkg::BitRange { i: PALLOC_CHUNK_PAGES / 2 + 1, n: PALLOC_CHUNK_PAGES / 2 - 1 }],
                base_chunk_idx + 1: [runtime_pkg::BitRange { i: 1, n: PALLOC_CHUNK_PAGES - 1 }],
                base_chunk_idx + 2: [runtime_pkg::BitRange { i: 0, n: PALLOC_CHUNK_PAGES - 1 }],
            },
        },
        "Free2": Test {
            npages: 2,
            before: { base_chunk_idx: [runtime_pkg::BitRange { i: 0, n: PALLOC_CHUNK_PAGES }] },
            frees: [
                page_base(base_chunk_idx, 0), page_base(base_chunk_idx, 2), page_base(base_chunk_idx, 4),
                page_base(base_chunk_idx, 6), page_base(base_chunk_idx, 8)
            ],
            after: { base_chunk_idx: [runtime_pkg::BitRange { i: 10, n: PALLOC_CHUNK_PAGES - 10 }] },
        },
        "Straddle2": Test {
            npages: 2,
            before: { base_chunk_idx: [runtime_pkg::BitRange { i: PALLOC_CHUNK_PAGES - 1, n: 1 }], base_chunk_idx + 1: [runtime_pkg::BitRange { i: 0, n: 1 }] },
            frees: [page_base(base_chunk_idx, PALLOC_CHUNK_PAGES - 1)],
            after: { base_chunk_idx: ([runtime_pkg::BitRange])::with_length(0), base_chunk_idx + 1: ([runtime_pkg::BitRange])::with_length(0) },
        },
        "Free5": Test {
            npages: 5,
            before: { base_chunk_idx: [runtime_pkg::BitRange { i: 0, n: PALLOC_CHUNK_PAGES }] },
            frees: [
                page_base(base_chunk_idx, 0), page_base(base_chunk_idx, 5), page_base(base_chunk_idx, 10),
                page_base(base_chunk_idx, 15), page_base(base_chunk_idx, 20)
            ],
            after: { base_chunk_idx: [runtime_pkg::BitRange { i: 25, n: PALLOC_CHUNK_PAGES - 25 }] },
        },
        "FreePallocChunkPages": Test {
            npages: PALLOC_CHUNK_PAGES,
            before: { base_chunk_idx: [runtime_pkg::BitRange { i: 0, n: PALLOC_CHUNK_PAGES }] },
            frees: [page_base(base_chunk_idx, 0)],
            after: { base_chunk_idx: ([runtime_pkg::BitRange])::with_length(0) },
        },
        "StraddlePallocChunkPages": Test {
            npages: PALLOC_CHUNK_PAGES,
            before: { base_chunk_idx: [runtime_pkg::BitRange { i: PALLOC_CHUNK_PAGES / 2, n: PALLOC_CHUNK_PAGES / 2 }], base_chunk_idx + 1: [runtime_pkg::BitRange { i: 0, n: PALLOC_CHUNK_PAGES / 2 }] },
            frees: [page_base(base_chunk_idx, PALLOC_CHUNK_PAGES / 2)],
            after: { base_chunk_idx: ([runtime_pkg::BitRange])::with_length(0), base_chunk_idx + 1: ([runtime_pkg::BitRange])::with_length(0) },
        },
        "StraddlePallocChunkPages+1": Test {
            npages: PALLOC_CHUNK_PAGES + 1,
            before: { base_chunk_idx: [runtime_pkg::BitRange { i: 0, n: PALLOC_CHUNK_PAGES }], base_chunk_idx + 1: [runtime_pkg::BitRange { i: 0, n: PALLOC_CHUNK_PAGES }] },
            frees: [page_base(base_chunk_idx, PALLOC_CHUNK_PAGES / 2)],
            after: { base_chunk_idx: [runtime_pkg::BitRange { i: 0, n: PALLOC_CHUNK_PAGES / 2 }], base_chunk_idx + 1: [runtime_pkg::BitRange { i: PALLOC_CHUNK_PAGES / 2 + 1, n: PALLOC_CHUNK_PAGES / 2 - 1 }] },
        },
        "FreePallocChunkPages*2": Test {
            npages: PALLOC_CHUNK_PAGES * 2,
            before: { base_chunk_idx: [runtime_pkg::BitRange { i: 0, n: PALLOC_CHUNK_PAGES }], base_chunk_idx + 1: [runtime_pkg::BitRange { i: 0, n: PALLOC_CHUNK_PAGES }] },
            frees: [page_base(base_chunk_idx, 0)],
            after: { base_chunk_idx: ([runtime_pkg::BitRange])::with_length(0), base_chunk_idx + 1: ([runtime_pkg::BitRange])::with_length(0) },
        },
        "StraddlePallocChunkPages*2": Test {
            npages: PALLOC_CHUNK_PAGES * 2,
            before: {
                base_chunk_idx: [runtime_pkg::BitRange { i: 0, n: PALLOC_CHUNK_PAGES }],
                base_chunk_idx + 1: [runtime_pkg::BitRange { i: 0, n: PALLOC_CHUNK_PAGES }],
                base_chunk_idx + 2: [runtime_pkg::BitRange { i: 0, n: PALLOC_CHUNK_PAGES }],
            },
            frees: [page_base(base_chunk_idx, PALLOC_CHUNK_PAGES / 2)],
            after: {
                base_chunk_idx: [runtime_pkg::BitRange { i: 0, n: PALLOC_CHUNK_PAGES / 2 }],
                base_chunk_idx + 1: ([runtime_pkg::BitRange])::with_length(0),
                base_chunk_idx + 2: [runtime_pkg::BitRange { i: PALLOC_CHUNK_PAGES / 2, n: PALLOC_CHUNK_PAGES / 2 }],
            },
        },
        "AllFreePallocChunkPages*7+5": Test {
            npages: PALLOC_CHUNK_PAGES * 7 + 5,
            before: {
                base_chunk_idx: [runtime_pkg::BitRange { i: 0, n: PALLOC_CHUNK_PAGES }],
                base_chunk_idx + 1: [runtime_pkg::BitRange { i: 0, n: PALLOC_CHUNK_PAGES }],
                base_chunk_idx + 2: [runtime_pkg::BitRange { i: 0, n: PALLOC_CHUNK_PAGES }],
                base_chunk_idx + 3: [runtime_pkg::BitRange { i: 0, n: PALLOC_CHUNK_PAGES }],
                base_chunk_idx + 4: [runtime_pkg::BitRange { i: 0, n: PALLOC_CHUNK_PAGES }],
                base_chunk_idx + 5: [runtime_pkg::BitRange { i: 0, n: PALLOC_CHUNK_PAGES }],
                base_chunk_idx + 6: [runtime_pkg::BitRange { i: 0, n: PALLOC_CHUNK_PAGES }],
                base_chunk_idx + 7: [runtime_pkg::BitRange { i: 0, n: PALLOC_CHUNK_PAGES }],
            },
            frees: [page_base(base_chunk_idx, 0)],
            after: {
                base_chunk_idx: ([runtime_pkg::BitRange])::with_length(0),
                base_chunk_idx + 1: ([runtime_pkg::BitRange])::with_length(0),
                base_chunk_idx + 2: ([runtime_pkg::BitRange])::with_length(0),
                base_chunk_idx + 3: ([runtime_pkg::BitRange])::with_length(0),
                base_chunk_idx + 4: ([runtime_pkg::BitRange])::with_length(0),
                base_chunk_idx + 5: ([runtime_pkg::BitRange])::with_length(0),
                base_chunk_idx + 6: ([runtime_pkg::BitRange])::with_length(0),
                base_chunk_idx + 7: [runtime_pkg::BitRange { i: 5, n: PALLOC_CHUNK_PAGES - 5 }],
            },
        },
    }
    if PALLOC_CHUNK_PAGES >= 512 {
        let palloc_chunk_pages: uint = PALLOC_CHUNK_PAGES
        tests["Free64"] = Test {
            npages: 64,
            before: { base_chunk_idx: [runtime_pkg::BitRange { i: 0, n: palloc_chunk_pages }] },
            frees: [page_base(base_chunk_idx, 0), page_base(base_chunk_idx, 64), page_base(base_chunk_idx, 128)],
            after: { base_chunk_idx: [runtime_pkg::BitRange { i: 192, n: palloc_chunk_pages - 192 }] },
        }
        tests["Free65"] = Test {
            npages: 65,
            before: { base_chunk_idx: [runtime_pkg::BitRange { i: 0, n: palloc_chunk_pages }] },
            frees: [page_base(base_chunk_idx, 0), page_base(base_chunk_idx, 65), page_base(base_chunk_idx, 130)],
            after: { base_chunk_idx: [runtime_pkg::BitRange { i: 195, n: palloc_chunk_pages - 195 }] },
        }
    }
    for (name, v) in tests {
        t.run(name, function(t: &testing::T) {
            let mutable b = new_page_alloc(v.before, nil)
            defer free_page_alloc(b)
            for addr in v.frees {
                b.free(addr, v.npages)
            }
            let want = new_page_alloc(v.after, nil)
            defer free_page_alloc(want)
            check_page_alloc(t, want, b)
        })
    }
}

export function test_page_alloc_alloc_and_free(mutable t: &testing::T) {
    if GOOS == "openbsd" and testing::short() {
        t.skip("skipping because virtual memory is limited; see #36210")
    }
    struct Hit {
        alloc: boolean,
        npages: uintptr,
        base: uintptr,
    }
    let tests: {string: struct { init: {ChunkIdx: [BitRange]}, hits: [Hit] }} = { "Chunks8": struct { init: {runtime_pkg::ChunkIdx: [runtime_pkg::BitRange]}, hits: [Hit] } { init: {
        base_chunk_idx: ([runtime_pkg::BitRange])::with_length(0),
        base_chunk_idx + 1: ([runtime_pkg::BitRange])::with_length(0),
        base_chunk_idx + 2: ([runtime_pkg::BitRange])::with_length(0),
        base_chunk_idx + 3: ([runtime_pkg::BitRange])::with_length(0),
        base_chunk_idx + 4: ([runtime_pkg::BitRange])::with_length(0),
        base_chunk_idx + 5: ([runtime_pkg::BitRange])::with_length(0),
        base_chunk_idx + 6: ([runtime_pkg::BitRange])::with_length(0),
        base_chunk_idx + 7: ([runtime_pkg::BitRange])::with_length(0),
    }, hits: [
        Hit { alloc: true, npages: PALLOC_CHUNK_PAGES * 8, base: page_base(base_chunk_idx, 0) },
        Hit { alloc: false, npages: PALLOC_CHUNK_PAGES * 8, base: page_base(base_chunk_idx, 0) },
        Hit { alloc: true, npages: PALLOC_CHUNK_PAGES * 8, base: page_base(base_chunk_idx, 0) },
        Hit { alloc: false, npages: PALLOC_CHUNK_PAGES * 8, base: page_base(base_chunk_idx, 0) },
        Hit { alloc: true, npages: PALLOC_CHUNK_PAGES * 8, base: page_base(base_chunk_idx, 0) },
        Hit { alloc: false, npages: PALLOC_CHUNK_PAGES * 8, base: page_base(base_chunk_idx, 0) },
        Hit { alloc: true, npages: 1, base: page_base(base_chunk_idx, 0) },
        Hit { alloc: false, npages: 1, base: page_base(base_chunk_idx, 0) },
        Hit { alloc: true, npages: PALLOC_CHUNK_PAGES * 8, base: page_base(base_chunk_idx, 0) }
    ] } }
    for (name, v) in tests {
        t.run(name, function(mutable t: &testing::T) {
            let mutable b = new_page_alloc(v.init, nil)
            defer free_page_alloc(b)
            for (iter, i) in v.hits {
                if i.alloc {
                    {
                        let (a, _) = b.alloc(i.npages)
                        if a != i.base {
                            t.fatalf("bad alloc #%d: want 0x%x, got 0x%x", iter + 1, i.base, a)
                        }
                    }
                } else {
                    b.free(i.base, i.npages)
                }
            }
        })
    }
}

// Copyright 2019 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// Translated from go1.27.5 src/runtime/mpagealloc_test.go
module runtime_test

import fmt
import internal.goos
import runtime as .
import testing
import unsafe as _

//go:linkname check_page_alloc runtime.checkPageAlloc
function check_page_alloc(mutable t: &testing::T, want: &PageAlloc, got: &PageAlloc) {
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
            let gb = got.palloc_data(i)
            let wb = want.palloc_data(i)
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

//go:linkname test_page_alloc_grow runtime.TestPageAllocGrow
export function test_page_alloc_grow(mutable t: &testing::T) {
    if GOOS == "openbsd" and testing::short() {
        t.skip("skipping because virtual memory is limited; see #36210")
    }
    struct Test {
        chunks: [ChunkIdx],
        in_use: [AddrRange],
    }
    let mutable tests = {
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
    if page_alloc64_bit != 0 and goos::IS_IOS == 0 {
        tests["ExtremelyDiscontiguous"] = Test { chunks: [base_chunk_idx, base_chunk_idx + 0x100000], in_use: [make_addr_range(page_base(base_chunk_idx, 0), page_base(base_chunk_idx + 1, 0)), make_addr_range(page_base(base_chunk_idx + 0x100000, 0), page_base(base_chunk_idx + 0x100001, 0))] }
    }
    for (name, v) in tests {
        t.run(name, function(mutable t: &testing::T) {
            let mutable x = ({ChunkIdx: [BitRange]})::new()
            for c in v.chunks {
                x[c] = []
            }
            let b = new_page_alloc(x, nil)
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

//go:linkname test_page_alloc_alloc runtime.TestPageAllocAlloc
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
    let mutable tests = {
        "AllFree1": Test {
            before: { base_chunk_idx: [] },
            scav: { base_chunk_idx: [any { 0, 1 }, any { 2, 2 }] },
            hits: [
                Hit { npages: 1, base: page_base(base_chunk_idx, 0), scav: page_size },
                Hit { npages: 1, base: page_base(base_chunk_idx, 1), scav: 0 },
                Hit { npages: 1, base: page_base(base_chunk_idx, 2), scav: page_size },
                Hit { npages: 1, base: page_base(base_chunk_idx, 3), scav: page_size },
                Hit { npages: 1, base: page_base(base_chunk_idx, 4), scav: 0 }
            ],
            after: { base_chunk_idx: [any { 0, 5 }] },
        },
        "ManyArena1": Test {
            before: {
                base_chunk_idx: [any { 0, palloc_chunk_pages }],
                base_chunk_idx + 1: [any { 0, palloc_chunk_pages }],
                base_chunk_idx + 2: [any { 0, palloc_chunk_pages - 1 }],
            },
            scav: {
                base_chunk_idx: [any { 0, palloc_chunk_pages }],
                base_chunk_idx + 1: [any { 0, palloc_chunk_pages }],
                base_chunk_idx + 2: [any { 0, palloc_chunk_pages }],
            },
            hits: [Hit { npages: 1, base: page_base(base_chunk_idx + 2, palloc_chunk_pages - 1), scav: page_size }],
            after: {
                base_chunk_idx: [any { 0, palloc_chunk_pages }],
                base_chunk_idx + 1: [any { 0, palloc_chunk_pages }],
                base_chunk_idx + 2: [any { 0, palloc_chunk_pages }],
            },
        },
        "NotContiguous1": Test {
            before: { base_chunk_idx: [any { 0, palloc_chunk_pages }], base_chunk_idx + 0xff: [any { 0, 0 }] },
            scav: { base_chunk_idx: [any { 0, palloc_chunk_pages }], base_chunk_idx + 0xff: [any { 0, palloc_chunk_pages }] },
            hits: [Hit { npages: 1, base: page_base(base_chunk_idx + 0xff, 0), scav: page_size }],
            after: { base_chunk_idx: [any { 0, palloc_chunk_pages }], base_chunk_idx + 0xff: [any { 0, 1 }] },
        },
        "AllFree2": Test {
            before: { base_chunk_idx: [] },
            scav: { base_chunk_idx: [any { 0, 3 }, any { 7, 1 }] },
            hits: [
                Hit { npages: 2, base: page_base(base_chunk_idx, 0), scav: 2 * page_size },
                Hit { npages: 2, base: page_base(base_chunk_idx, 2), scav: page_size },
                Hit { npages: 2, base: page_base(base_chunk_idx, 4), scav: 0 },
                Hit { npages: 2, base: page_base(base_chunk_idx, 6), scav: page_size },
                Hit { npages: 2, base: page_base(base_chunk_idx, 8), scav: 0 }
            ],
            after: { base_chunk_idx: [any { 0, 10 }] },
        },
        "Straddle2": Test {
            before: { base_chunk_idx: [any { 0, palloc_chunk_pages - 1 }], base_chunk_idx + 1: [any { 1, palloc_chunk_pages - 1 }] },
            scav: { base_chunk_idx: [any { palloc_chunk_pages - 1, 1 }], base_chunk_idx + 1: [] },
            hits: [Hit { npages: 2, base: page_base(base_chunk_idx, palloc_chunk_pages - 1), scav: page_size }],
            after: { base_chunk_idx: [any { 0, palloc_chunk_pages }], base_chunk_idx + 1: [any { 0, palloc_chunk_pages }] },
        },
        "AllFree5": Test {
            before: { base_chunk_idx: [] },
            scav: { base_chunk_idx: [any { 0, 8 }, any { 9, 1 }, any { 17, 5 }] },
            hits: [
                Hit { npages: 5, base: page_base(base_chunk_idx, 0), scav: 5 * page_size },
                Hit { npages: 5, base: page_base(base_chunk_idx, 5), scav: 4 * page_size },
                Hit { npages: 5, base: page_base(base_chunk_idx, 10), scav: 0 },
                Hit { npages: 5, base: page_base(base_chunk_idx, 15), scav: 3 * page_size },
                Hit { npages: 5, base: page_base(base_chunk_idx, 20), scav: 2 * page_size }
            ],
            after: { base_chunk_idx: [any { 0, 25 }] },
        },
        "ExhaustPallocChunkPages-3": Test {
            before: { base_chunk_idx: [] },
            scav: { base_chunk_idx: [any { 10, 1 }] },
            hits: [
                Hit { npages: palloc_chunk_pages - 3, base: page_base(base_chunk_idx, 0), scav: page_size },
                Hit { npages: palloc_chunk_pages - 3, base: 0, scav: 0 },
                Hit { npages: 1, base: page_base(base_chunk_idx, palloc_chunk_pages - 3), scav: 0 },
                Hit { npages: 2, base: page_base(base_chunk_idx, palloc_chunk_pages - 2), scav: 0 },
                Hit { npages: 1, base: 0, scav: 0 },
                Hit { npages: palloc_chunk_pages - 3, base: 0, scav: 0 }
            ],
            after: { base_chunk_idx: [any { 0, palloc_chunk_pages }] },
        },
        "AllFreePallocChunkPages": Test {
            before: { base_chunk_idx: [] },
            scav: { base_chunk_idx: [any { 0, 1 }, any { palloc_chunk_pages - 1, 1 }] },
            hits: [Hit { npages: palloc_chunk_pages, base: page_base(base_chunk_idx, 0), scav: 2 * page_size }, Hit { npages: palloc_chunk_pages, base: 0, scav: 0 }, Hit { npages: 1, base: 0, scav: 0 }],
            after: { base_chunk_idx: [any { 0, palloc_chunk_pages }] },
        },
        "StraddlePallocChunkPages+1": Test {
            before: { base_chunk_idx: [any { 0, palloc_chunk_pages / 2 }], base_chunk_idx + 1: [] },
            scav: { base_chunk_idx: [any { 0, palloc_chunk_pages }], base_chunk_idx + 1: [any { 0, palloc_chunk_pages }] },
            hits: [Hit { npages: palloc_chunk_pages + 1, base: page_base(base_chunk_idx, palloc_chunk_pages / 2), scav: (palloc_chunk_pages + 1) * page_size }, Hit { npages: palloc_chunk_pages, base: 0, scav: 0 }, Hit { npages: 1, base: page_base(base_chunk_idx + 1, palloc_chunk_pages / 2 + 1), scav: page_size }],
            after: { base_chunk_idx: [any { 0, palloc_chunk_pages }], base_chunk_idx + 1: [any { 0, palloc_chunk_pages / 2 + 2 }] },
        },
        "AllFreePallocChunkPages*2": Test {
            before: { base_chunk_idx: [], base_chunk_idx + 1: [] },
            scav: { base_chunk_idx: [], base_chunk_idx + 1: [] },
            hits: [Hit { npages: palloc_chunk_pages * 2, base: page_base(base_chunk_idx, 0), scav: 0 }, Hit { npages: palloc_chunk_pages * 2, base: 0, scav: 0 }, Hit { npages: 1, base: 0, scav: 0 }],
            after: { base_chunk_idx: [any { 0, palloc_chunk_pages }], base_chunk_idx + 1: [any { 0, palloc_chunk_pages }] },
        },
        "NotContiguousPallocChunkPages*2": Test {
            before: { base_chunk_idx: [], base_chunk_idx + 0x40: [], base_chunk_idx + 0x41: [] },
            scav: {
                base_chunk_idx: [any { 0, palloc_chunk_pages }],
                base_chunk_idx + 0x40: [],
                base_chunk_idx + 0x41: [],
            },
            hits: [Hit { npages: palloc_chunk_pages * 2, base: page_base(base_chunk_idx + 0x40, 0), scav: 0 }, Hit { npages: 21, base: page_base(base_chunk_idx, 0), scav: 21 * page_size }, Hit { npages: 1, base: page_base(base_chunk_idx, 21), scav: page_size }],
            after: {
                base_chunk_idx: [any { 0, 22 }],
                base_chunk_idx + 0x40: [any { 0, palloc_chunk_pages }],
                base_chunk_idx + 0x41: [any { 0, palloc_chunk_pages }],
            },
        },
        "StraddlePallocChunkPages*5/4": Test {
            before: {
                base_chunk_idx: [any { 0, palloc_chunk_pages }],
                base_chunk_idx + 1: [any { 0, palloc_chunk_pages * 3 / 4 }],
                base_chunk_idx + 2: [any { 0, palloc_chunk_pages * 3 / 4 }],
                base_chunk_idx + 3: [any { 0, 0 }],
            },
            scav: {
                base_chunk_idx: [any { 0, palloc_chunk_pages }],
                base_chunk_idx + 1: [any { palloc_chunk_pages / 2, palloc_chunk_pages / 4 + 1 }],
                base_chunk_idx + 2: [any { palloc_chunk_pages / 3, 1 }],
                base_chunk_idx + 3: [any { palloc_chunk_pages * 2 / 3, 1 }],
            },
            hits: [Hit { npages: palloc_chunk_pages * 5 / 4, base: page_base(base_chunk_idx + 2, palloc_chunk_pages * 3 / 4), scav: page_size }, Hit { npages: palloc_chunk_pages * 5 / 4, base: 0, scav: 0 }, Hit { npages: 1, base: page_base(base_chunk_idx + 1, palloc_chunk_pages * 3 / 4), scav: page_size }],
            after: {
                base_chunk_idx: [any { 0, palloc_chunk_pages }],
                base_chunk_idx + 1: [any { 0, palloc_chunk_pages * 3 / 4 + 1 }],
                base_chunk_idx + 2: [any { 0, palloc_chunk_pages }],
                base_chunk_idx + 3: [any { 0, palloc_chunk_pages }],
            },
        },
    }
    if palloc_chunk_pages >= 512 {
        tests["AllFree64"] = Test {
            before: { base_chunk_idx: [] },
            scav: { base_chunk_idx: [any { 21, 1 }, any { 63, 65 }] },
            hits: [Hit { npages: 64, base: page_base(base_chunk_idx, 0), scav: 2 * page_size }, Hit { npages: 64, base: page_base(base_chunk_idx, 64), scav: 64 * page_size }, Hit { npages: 64, base: page_base(base_chunk_idx, 128), scav: 0 }],
            after: { base_chunk_idx: [any { 0, 192 }] },
        }
        tests["AllFree65"] = Test {
            before: { base_chunk_idx: [] },
            scav: { base_chunk_idx: [any { 129, 1 }] },
            hits: [Hit { npages: 65, base: page_base(base_chunk_idx, 0), scav: 0 }, Hit { npages: 65, base: page_base(base_chunk_idx, 65), scav: page_size }, Hit { npages: 65, base: page_base(base_chunk_idx, 130), scav: 0 }],
            after: { base_chunk_idx: [any { 0, 195 }] },
        }
        tests["StraddlePallocChunkPages"] = Test {
            before: { base_chunk_idx: [any { 0, palloc_chunk_pages / 2 }], base_chunk_idx + 1: [any { palloc_chunk_pages / 2, palloc_chunk_pages / 2 }] },
            scav: { base_chunk_idx: [], base_chunk_idx + 1: [any { 3, 100 }] },
            hits: [Hit { npages: palloc_chunk_pages, base: page_base(base_chunk_idx, palloc_chunk_pages / 2), scav: 100 * page_size }, Hit { npages: palloc_chunk_pages, base: 0, scav: 0 }, Hit { npages: 1, base: 0, scav: 0 }],
            after: { base_chunk_idx: [any { 0, palloc_chunk_pages }], base_chunk_idx + 1: [any { 0, palloc_chunk_pages }] },
        }
        tests["AllFreePallocChunkPages*7+5"] = Test {
            before: {
                base_chunk_idx: [],
                base_chunk_idx + 1: [],
                base_chunk_idx + 2: [],
                base_chunk_idx + 3: [],
                base_chunk_idx + 4: [],
                base_chunk_idx + 5: [],
                base_chunk_idx + 6: [],
                base_chunk_idx + 7: [],
            },
            scav: {
                base_chunk_idx: [any { 50, 1 }],
                base_chunk_idx + 1: [any { 31, 1 }],
                base_chunk_idx + 2: [any { 7, 1 }],
                base_chunk_idx + 3: [any { 200, 1 }],
                base_chunk_idx + 4: [any { 3, 1 }],
                base_chunk_idx + 5: [any { 51, 1 }],
                base_chunk_idx + 6: [any { 20, 1 }],
                base_chunk_idx + 7: [any { 1, 1 }],
            },
            hits: [Hit { npages: palloc_chunk_pages * 7 + 5, base: page_base(base_chunk_idx, 0), scav: 8 * page_size }, Hit { npages: palloc_chunk_pages * 7 + 5, base: 0, scav: 0 }, Hit { npages: 1, base: page_base(base_chunk_idx + 7, 5), scav: 0 }],
            after: {
                base_chunk_idx: [any { 0, palloc_chunk_pages }],
                base_chunk_idx + 1: [any { 0, palloc_chunk_pages }],
                base_chunk_idx + 2: [any { 0, palloc_chunk_pages }],
                base_chunk_idx + 3: [any { 0, palloc_chunk_pages }],
                base_chunk_idx + 4: [any { 0, palloc_chunk_pages }],
                base_chunk_idx + 5: [any { 0, palloc_chunk_pages }],
                base_chunk_idx + 6: [any { 0, palloc_chunk_pages }],
                base_chunk_idx + 7: [any { 0, 6 }],
            },
        }
        tests["StraddlePallocChunkPages*2"] = Test {
            before: {
                base_chunk_idx: [any { 0, palloc_chunk_pages / 2 }],
                base_chunk_idx + 1: [],
                base_chunk_idx + 2: [any { palloc_chunk_pages / 2, palloc_chunk_pages / 2 }],
            },
            scav: {
                base_chunk_idx: [any { 0, 7 }],
                base_chunk_idx + 1: [any { 3, 5 }, any { 121, 10 }],
                base_chunk_idx + 2: [any { palloc_chunk_pages / 2 + 12, 2 }],
            },
            hits: [Hit { npages: palloc_chunk_pages * 2, base: page_base(base_chunk_idx, palloc_chunk_pages / 2), scav: 15 * page_size }, Hit { npages: palloc_chunk_pages * 2, base: 0, scav: 0 }, Hit { npages: 1, base: 0, scav: 0 }],
            after: {
                base_chunk_idx: [any { 0, palloc_chunk_pages }],
                base_chunk_idx + 1: [any { 0, palloc_chunk_pages }],
                base_chunk_idx + 2: [any { 0, palloc_chunk_pages }],
            },
        }
    }
    if page_alloc64_bit != 0 and goos::IS_IOS == 0 {
        const CHUNK_IDX_BIG_JUMP = 0x100000
        let sums_per_phys_page = chunk_idx(phys_page_size / palloc_sum_bytes)
        let base_chunk_idx = base_chunk_idx & ~(sums_per_phys_page - 1)
        tests["DiscontiguousMappedSumBoundary"] = Test {
            before: { base_chunk_idx + sums_per_phys_page - 1: [], base_chunk_idx + CHUNK_IDX_BIG_JUMP: [] },
            scav: { base_chunk_idx + sums_per_phys_page - 1: [], base_chunk_idx + CHUNK_IDX_BIG_JUMP: [] },
            hits: [
                Hit { npages: palloc_chunk_pages - 1, base: page_base(base_chunk_idx + sums_per_phys_page - 1, 0), scav: 0 },
                Hit { npages: 1, base: page_base(base_chunk_idx + sums_per_phys_page - 1, palloc_chunk_pages - 1), scav: 0 },
                Hit { npages: 1, base: page_base(base_chunk_idx + CHUNK_IDX_BIG_JUMP, 0), scav: 0 },
                Hit { npages: palloc_chunk_pages - 1, base: page_base(base_chunk_idx + CHUNK_IDX_BIG_JUMP, 1), scav: 0 },
                Hit { npages: 1, base: 0, scav: 0 }
            ],
            after: { base_chunk_idx + sums_per_phys_page - 1: [any { 0, palloc_chunk_pages }], base_chunk_idx + CHUNK_IDX_BIG_JUMP: [any { 0, palloc_chunk_pages }] },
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
                base_chunk_idx + CHUNK_IDX_BIG_JUMP * 0: [any { 0, palloc_chunk_pages - 1 }],
                base_chunk_idx + CHUNK_IDX_BIG_JUMP * 1 + CHUNK_IDX_SMALL_OFFSET: [any { 0, palloc_chunk_pages - 10 }, any { palloc_chunk_pages - 1, 1 }],
                base_chunk_idx + CHUNK_IDX_BIG_JUMP * 2: [],
            },
            scav: {
                base_chunk_idx + CHUNK_IDX_BIG_JUMP * 0: [],
                base_chunk_idx + CHUNK_IDX_BIG_JUMP * 1 + CHUNK_IDX_SMALL_OFFSET: [],
                base_chunk_idx + CHUNK_IDX_BIG_JUMP * 2: [],
            },
            hits: [Hit { npages: 1, base: page_base(base_chunk_idx, palloc_chunk_pages - 1), scav: 0 }, Hit { npages: 100, base: page_base(base_chunk_idx + CHUNK_IDX_BIG_JUMP * 2, 0), scav: 0 }, Hit { npages: 9, base: page_base(base_chunk_idx + CHUNK_IDX_BIG_JUMP * 1 + CHUNK_IDX_SMALL_OFFSET, palloc_chunk_pages - 10), scav: 0 }],
            after: {
                base_chunk_idx + CHUNK_IDX_BIG_JUMP * 0: [any { 0, palloc_chunk_pages }],
                base_chunk_idx + CHUNK_IDX_BIG_JUMP * 1 + CHUNK_IDX_SMALL_OFFSET: [any { 0, palloc_chunk_pages }],
                base_chunk_idx + CHUNK_IDX_BIG_JUMP * 2: [any { 0, 100 }],
            },
        }
    }
    for (name, v) in tests {
        t.run(name, function(mutable t: &testing::T) {
            let b = new_page_alloc(v.before, v.scav)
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

//go:linkname test_page_alloc_exhaust runtime.TestPageAllocExhaust
export function test_page_alloc_exhaust(mutable t: &testing::T) {
    if GOOS == "openbsd" and testing::short() {
        t.skip("skipping because virtual memory is limited; see #36210")
    }
    for npages in [1, 2, 3, 4, 5, 8, 16, 64, 1024, 1025, 2048, 2049] {
        t.run(fmt::sprintf("%d", npages), function(mutable t: &testing::T) {
            let mutable b_desc = ({ChunkIdx: [BitRange]})::new()
            {
                let mutable i = chunk_idx(0)
                while i < 4 {
                    b_desc[base_chunk_idx + i] = []
                    i += 1
                }
            }
            let b = new_page_alloc(b_desc, nil)
            defer free_page_alloc(b)
            let n_alloc = palloc_chunk_pages * 4 / (npages as integer)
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
                let mutable i = chunk_idx(0)
                while i < 4 {
                    if alloc_pages >= palloc_chunk_pages {
                        want_desc[base_chunk_idx + i] = [any { 0, palloc_chunk_pages }]
                        alloc_pages -= palloc_chunk_pages
                    } else if alloc_pages > 0 {
                        want_desc[base_chunk_idx + i] = [any { 0, alloc_pages as uint }]
                        alloc_pages = 0
                    } else {
                        want_desc[base_chunk_idx + i] = []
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

//go:linkname test_page_alloc_free runtime.TestPageAllocFree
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
    let mutable tests = {
        "Free1": Test {
            npages: 1,
            before: { base_chunk_idx: [any { 0, palloc_chunk_pages }] },
            frees: [
                page_base(base_chunk_idx, 0), page_base(base_chunk_idx, 1), page_base(base_chunk_idx, 2),
                page_base(base_chunk_idx, 3), page_base(base_chunk_idx, 4)
            ],
            after: { base_chunk_idx: [any { 5, palloc_chunk_pages - 5 }] },
        },
        "ManyArena1": Test {
            npages: 1,
            before: {
                base_chunk_idx: [any { 0, palloc_chunk_pages }],
                base_chunk_idx + 1: [any { 0, palloc_chunk_pages }],
                base_chunk_idx + 2: [any { 0, palloc_chunk_pages }],
            },
            frees: [page_base(base_chunk_idx, palloc_chunk_pages / 2), page_base(base_chunk_idx + 1, 0), page_base(base_chunk_idx + 2, palloc_chunk_pages - 1)],
            after: {
                base_chunk_idx: [any { 0, palloc_chunk_pages / 2 }, any { palloc_chunk_pages / 2 + 1, palloc_chunk_pages / 2 - 1 }],
                base_chunk_idx + 1: [any { 1, palloc_chunk_pages - 1 }],
                base_chunk_idx + 2: [any { 0, palloc_chunk_pages - 1 }],
            },
        },
        "Free2": Test {
            npages: 2,
            before: { base_chunk_idx: [any { 0, palloc_chunk_pages }] },
            frees: [
                page_base(base_chunk_idx, 0), page_base(base_chunk_idx, 2), page_base(base_chunk_idx, 4),
                page_base(base_chunk_idx, 6), page_base(base_chunk_idx, 8)
            ],
            after: { base_chunk_idx: [any { 10, palloc_chunk_pages - 10 }] },
        },
        "Straddle2": Test {
            npages: 2,
            before: { base_chunk_idx: [any { palloc_chunk_pages - 1, 1 }], base_chunk_idx + 1: [any { 0, 1 }] },
            frees: [page_base(base_chunk_idx, palloc_chunk_pages - 1)],
            after: { base_chunk_idx: [], base_chunk_idx + 1: [] },
        },
        "Free5": Test {
            npages: 5,
            before: { base_chunk_idx: [any { 0, palloc_chunk_pages }] },
            frees: [
                page_base(base_chunk_idx, 0), page_base(base_chunk_idx, 5), page_base(base_chunk_idx, 10),
                page_base(base_chunk_idx, 15), page_base(base_chunk_idx, 20)
            ],
            after: { base_chunk_idx: [any { 25, palloc_chunk_pages - 25 }] },
        },
        "FreePallocChunkPages": Test {
            npages: palloc_chunk_pages,
            before: { base_chunk_idx: [any { 0, palloc_chunk_pages }] },
            frees: [page_base(base_chunk_idx, 0)],
            after: { base_chunk_idx: [] },
        },
        "StraddlePallocChunkPages": Test {
            npages: palloc_chunk_pages,
            before: { base_chunk_idx: [any { palloc_chunk_pages / 2, palloc_chunk_pages / 2 }], base_chunk_idx + 1: [any { 0, palloc_chunk_pages / 2 }] },
            frees: [page_base(base_chunk_idx, palloc_chunk_pages / 2)],
            after: { base_chunk_idx: [], base_chunk_idx + 1: [] },
        },
        "StraddlePallocChunkPages+1": Test {
            npages: palloc_chunk_pages + 1,
            before: { base_chunk_idx: [any { 0, palloc_chunk_pages }], base_chunk_idx + 1: [any { 0, palloc_chunk_pages }] },
            frees: [page_base(base_chunk_idx, palloc_chunk_pages / 2)],
            after: { base_chunk_idx: [any { 0, palloc_chunk_pages / 2 }], base_chunk_idx + 1: [any { palloc_chunk_pages / 2 + 1, palloc_chunk_pages / 2 - 1 }] },
        },
        "FreePallocChunkPages*2": Test {
            npages: palloc_chunk_pages * 2,
            before: { base_chunk_idx: [any { 0, palloc_chunk_pages }], base_chunk_idx + 1: [any { 0, palloc_chunk_pages }] },
            frees: [page_base(base_chunk_idx, 0)],
            after: { base_chunk_idx: [], base_chunk_idx + 1: [] },
        },
        "StraddlePallocChunkPages*2": Test {
            npages: palloc_chunk_pages * 2,
            before: {
                base_chunk_idx: [any { 0, palloc_chunk_pages }],
                base_chunk_idx + 1: [any { 0, palloc_chunk_pages }],
                base_chunk_idx + 2: [any { 0, palloc_chunk_pages }],
            },
            frees: [page_base(base_chunk_idx, palloc_chunk_pages / 2)],
            after: {
                base_chunk_idx: [any { 0, palloc_chunk_pages / 2 }],
                base_chunk_idx + 1: [],
                base_chunk_idx + 2: [any { palloc_chunk_pages / 2, palloc_chunk_pages / 2 }],
            },
        },
        "AllFreePallocChunkPages*7+5": Test {
            npages: palloc_chunk_pages * 7 + 5,
            before: {
                base_chunk_idx: [any { 0, palloc_chunk_pages }],
                base_chunk_idx + 1: [any { 0, palloc_chunk_pages }],
                base_chunk_idx + 2: [any { 0, palloc_chunk_pages }],
                base_chunk_idx + 3: [any { 0, palloc_chunk_pages }],
                base_chunk_idx + 4: [any { 0, palloc_chunk_pages }],
                base_chunk_idx + 5: [any { 0, palloc_chunk_pages }],
                base_chunk_idx + 6: [any { 0, palloc_chunk_pages }],
                base_chunk_idx + 7: [any { 0, palloc_chunk_pages }],
            },
            frees: [page_base(base_chunk_idx, 0)],
            after: {
                base_chunk_idx: [],
                base_chunk_idx + 1: [],
                base_chunk_idx + 2: [],
                base_chunk_idx + 3: [],
                base_chunk_idx + 4: [],
                base_chunk_idx + 5: [],
                base_chunk_idx + 6: [],
                base_chunk_idx + 7: [any { 5, palloc_chunk_pages - 5 }],
            },
        },
    }
    if palloc_chunk_pages >= 512 {
        let palloc_chunk_pages: uint = palloc_chunk_pages
        tests["Free64"] = Test {
            npages: 64,
            before: { base_chunk_idx: [any { 0, palloc_chunk_pages }] },
            frees: [page_base(base_chunk_idx, 0), page_base(base_chunk_idx, 64), page_base(base_chunk_idx, 128)],
            after: { base_chunk_idx: [any { 192, palloc_chunk_pages - 192 }] },
        }
        tests["Free65"] = Test {
            npages: 65,
            before: { base_chunk_idx: [any { 0, palloc_chunk_pages }] },
            frees: [page_base(base_chunk_idx, 0), page_base(base_chunk_idx, 65), page_base(base_chunk_idx, 130)],
            after: { base_chunk_idx: [any { 195, palloc_chunk_pages - 195 }] },
        }
    }
    for (name, v) in tests {
        t.run(name, function(t: &testing::T) {
            let b = new_page_alloc(v.before, nil)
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

//go:linkname test_page_alloc_alloc_and_free runtime.TestPageAllocAllocAndFree
export function test_page_alloc_alloc_and_free(mutable t: &testing::T) {
    if GOOS == "openbsd" and testing::short() {
        t.skip("skipping because virtual memory is limited; see #36210")
    }
    struct Hit {
        alloc: boolean,
        npages: uintptr,
        base: uintptr,
    }
    let tests = { "Chunks8": struct { init: {any: [any]}, hits: [Hit] } { init: {
        base_chunk_idx: [],
        base_chunk_idx + 1: [],
        base_chunk_idx + 2: [],
        base_chunk_idx + 3: [],
        base_chunk_idx + 4: [],
        base_chunk_idx + 5: [],
        base_chunk_idx + 6: [],
        base_chunk_idx + 7: [],
    }, hits: [
        Hit { alloc: true, npages: palloc_chunk_pages * 8, base: page_base(base_chunk_idx, 0) },
        Hit { alloc: false, npages: palloc_chunk_pages * 8, base: page_base(base_chunk_idx, 0) },
        Hit { alloc: true, npages: palloc_chunk_pages * 8, base: page_base(base_chunk_idx, 0) },
        Hit { alloc: false, npages: palloc_chunk_pages * 8, base: page_base(base_chunk_idx, 0) },
        Hit { alloc: true, npages: palloc_chunk_pages * 8, base: page_base(base_chunk_idx, 0) },
        Hit { alloc: false, npages: palloc_chunk_pages * 8, base: page_base(base_chunk_idx, 0) },
        Hit { alloc: true, npages: 1, base: page_base(base_chunk_idx, 0) },
        Hit { alloc: false, npages: 1, base: page_base(base_chunk_idx, 0) },
        Hit { alloc: true, npages: palloc_chunk_pages * 8, base: page_base(base_chunk_idx, 0) }
    ] } }
    for (name, v) in tests {
        t.run(name, function(mutable t: &testing::T) {
            let b = new_page_alloc(v.init, nil)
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

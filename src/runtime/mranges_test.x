// Copyright 2020 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// Translated from go1.27.5 src/runtime/mranges_test.go
module runtime_test

import runtime as .
import testing
import unsafe as _

//go:linkname validate_addr_ranges runtime.validateAddrRanges
function validate_addr_ranges(mutable t: &testing::T, a: &AddrRanges, want: [AddrRange]...) {
    let ranges = a.ranges()
    if ranges.length() != want.length() {
        t.errorf("want %v, got %v", want, ranges)
        t.fatal("different lengths")
    }
    let mutable got_total_bytes = 0 as uintptr
    let mutable want_total_bytes = 0 as uintptr
    for i in ranges {
        got_total_bytes += ranges[i].size()
        want_total_bytes += want[i].size()
        if ranges[i].base() >= ranges[i].limit() {
            t.error("empty range found")
        }
        if not ranges[i].equals(want[i]) {
            t.errorf("range %d: got [0x%x, 0x%x), want [0x%x, 0x%x)", i, ranges[i].base(), ranges[i].limit(), want[i].base(), want[i].limit())
        }
        if i != 0 {
            if ranges[i - 1].base() >= ranges[i].base() {
                t.errorf("ranges %d and %d are out of sorted order", i - 1, i)
            }
            if ranges[i - 1].limit() == ranges[i].base() {
                t.errorf("ranges %d and %d should have coalesced", i - 1, i)
            }
            if ranges[i - 1].limit() > ranges[i].base() {
                t.errorf("ranges %d and %d overlap", i - 1, i)
            }
        }
    }
    if want_total_bytes != got_total_bytes {
        t.errorf("expected %d total bytes, got %d", want_total_bytes, got_total_bytes)
    }
    {
        let b = a.total_bytes()
        if b != got_total_bytes {
            t.errorf("inconsistent total bytes: want %d, got %d", got_total_bytes, b)
        }
    }
    if t.failed() {
        t.errorf("addrRanges: %v", ranges)
        t.fatal("detected bad addrRanges")
    }
}

//go:linkname test_addr_ranges_add runtime.TestAddrRangesAdd
export function test_addr_ranges_add(t: &testing::T) {
    let mutable a = new_addr_ranges()
    a.add(make_addr_range(512, 1024))
    validate_addr_ranges(t, &a, make_addr_range(512, 1024))
    a.add(make_addr_range(1024, 2048))
    validate_addr_ranges(t, &a, make_addr_range(512, 2048))
    a.add(make_addr_range(4096, 8192))
    validate_addr_ranges(t, &a, make_addr_range(512, 2048), make_addr_range(4096, 8192))
    a.add(make_addr_range(3776, 4096))
    validate_addr_ranges(t, &a, make_addr_range(512, 2048), make_addr_range(3776, 8192))
    a.add(make_addr_range(2048, 3776))
    validate_addr_ranges(t, &a, make_addr_range(512, 8192))
    let mutable expected_ranges: [AddrRange] = [make_addr_range(512, 8192)]
    {
        let mutable i = 0 as uintptr
        while i < 64 {
            let d_range = make_addr_range(8192 + (i + 1) * 2048, 8192 + (i + 1) * 2048 + 10)
            a.add(d_range)
            expected_ranges = expected_ranges.appending(d_range)
            validate_addr_ranges(t, &a, expected_ranges...)
            i += 1
        }
    }
    let mutable bottom_ranges: [AddrRange] = nil
    {
        let mutable i = 0 as uintptr
        while i < 63 {
            let d_range = make_addr_range(8 + i * 8, 8 + i * 8 + 4)
            a.add(d_range)
            bottom_ranges = bottom_ranges.appending(d_range)
            validate_addr_ranges(t, &a, bottom_ranges.extend(expected_ranges)...)
            i += 1
        }
    }
}

//go:linkname test_addr_ranges_find_succ runtime.TestAddrRangesFindSucc
export function test_addr_ranges_find_succ(mutable t: &testing::T) {
    let mutable large: [AddrRange] = nil
    {
        let mutable i = 0
        while i < 100 {
            large = large.appending(make_addr_range(5 + (i as uintptr) * 5, 5 + (i as uintptr) * 5 + 3))
            i += 1
        }
    }
    struct Testt {
        name: string,
        base: uintptr,
        expect: integer,
        ranges: [AddrRange],
    }
    let tests: [Testt] = [Testt { name: "Empty", base: 12, expect: 0, ranges: [] }, Testt { name: "OneBefore", base: 12, expect: 0, ranges: [make_addr_range(14, 16)] }, Testt { name: "OneWithin", base: 14, expect: 1, ranges: [make_addr_range(14, 16)] }, Testt { name: "OneAfterLimit", base: 16, expect: 1, ranges: [make_addr_range(14, 16)] }, Testt { name: "OneAfter", base: 17, expect: 1, ranges: [make_addr_range(14, 16)] }, Testt {
        name: "ThreeBefore",
        base: 3,
        expect: 0,
        ranges: [make_addr_range(6, 10), make_addr_range(12, 16), make_addr_range(19, 22)],
    }, Testt {
        name: "ThreeAfter",
        base: 24,
        expect: 3,
        ranges: [make_addr_range(6, 10), make_addr_range(12, 16), make_addr_range(19, 22)],
    }, Testt {
        name: "ThreeBetween",
        base: 11,
        expect: 1,
        ranges: [make_addr_range(6, 10), make_addr_range(12, 16), make_addr_range(19, 22)],
    }, Testt {
        name: "ThreeWithin",
        base: 9,
        expect: 1,
        ranges: [make_addr_range(6, 10), make_addr_range(12, 16), make_addr_range(19, 22)],
    }, Testt { name: "Zero", base: 0, expect: 1, ranges: [make_addr_range(0, 10)] }, Testt { name: "Max", base: ~(0 as uintptr), expect: 1, ranges: [make_addr_range(~(0 as uintptr) - 5, ~(0 as uintptr))] }, Testt { name: "LargeBefore", base: 2, expect: 0, ranges: large }, Testt { name: "LargeAfter", base: 5 + (large.length() as uintptr) * 5 + 30, expect: large.length(), ranges: large }, Testt { name: "LargeBetweenLow", base: 14, expect: 2, ranges: large }, Testt { name: "LargeBetweenHigh", base: 249, expect: 49, ranges: large }, Testt { name: "LargeWithinLow", base: 25, expect: 5, ranges: large }, Testt { name: "LargeWithinHigh", base: 396, expect: 79, ranges: large }, Testt { name: "LargeWithinMiddle", base: 250, expect: 50, ranges: large }]
    for test in tests {
        t.run(test.name, function(mutable t: &testing::T) {
            let a = make_addr_ranges(test.ranges...)
            let i = a.find_succ(test.base)
            if i != test.expect {
                t.fatalf("expected %d, got %d", test.expect, i)
            }
        })
    }
}

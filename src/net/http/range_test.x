// Copyright 2011 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// X 0.0.1 — src/net/http/range_test.x
module http

import runtime.metrics
import strings
import testing

export let parse_range_tests: [struct { s: string, length: int64, r: [HttpRange] }] = [
    struct { s: string, length: int64, r: [HttpRange] } { s: "", length: 0, r: nil },
    struct { s: string, length: int64, r: [HttpRange] } { s: "", length: 1000, r: nil },
    struct { s: string, length: int64, r: [HttpRange] } { s: "foo", length: 0, r: nil },
    struct { s: string, length: int64, r: [HttpRange] } { s: "bytes=", length: 0, r: nil },
    struct { s: string, length: int64, r: [HttpRange] } { s: "bytes=7", length: 10, r: nil },
    struct { s: string, length: int64, r: [HttpRange] } { s: "bytes= 7 ", length: 10, r: nil },
    struct { s: string, length: int64, r: [HttpRange] } { s: "bytes=1-", length: 0, r: nil },
    struct { s: string, length: int64, r: [HttpRange] } { s: "bytes=5-4", length: 10, r: nil },
    struct { s: string, length: int64, r: [HttpRange] } { s: "bytes=0-2,5-4", length: 10, r: nil },
    struct { s: string, length: int64, r: [HttpRange] } { s: "bytes=2-5,4-3", length: 10, r: nil },
    struct { s: string, length: int64, r: [HttpRange] } { s: "bytes=--5,4--3", length: 10, r: nil },
    struct { s: string, length: int64, r: [HttpRange] } { s: "bytes=A-", length: 10, r: nil },
    struct { s: string, length: int64, r: [HttpRange] } { s: "bytes=A- ", length: 10, r: nil },
    struct { s: string, length: int64, r: [HttpRange] } { s: "bytes=A-Z", length: 10, r: nil },
    struct { s: string, length: int64, r: [HttpRange] } { s: "bytes= -Z", length: 10, r: nil },
    struct { s: string, length: int64, r: [HttpRange] } { s: "bytes=5-Z", length: 10, r: nil },
    struct { s: string, length: int64, r: [HttpRange] } { s: "bytes=Ran-dom, garbage", length: 10, r: nil },
    struct { s: string, length: int64, r: [HttpRange] } { s: "bytes=0x01-0x02", length: 10, r: nil },
    struct { s: string, length: int64, r: [HttpRange] } { s: "bytes=         ", length: 10, r: nil },
    struct { s: string, length: int64, r: [HttpRange] } { s: "bytes= , , ,   ", length: 10, r: nil },
    struct { s: string, length: int64, r: [HttpRange] } { s: "bytes=0-9", length: 10, r: [HttpRange { start: 0, length: 10 }] },
    struct { s: string, length: int64, r: [HttpRange] } { s: "bytes=0-", length: 10, r: [HttpRange { start: 0, length: 10 }] },
    struct { s: string, length: int64, r: [HttpRange] } { s: "bytes=5-", length: 10, r: [HttpRange { start: 5, length: 5 }] },
    struct { s: string, length: int64, r: [HttpRange] } { s: "bytes=0-20", length: 10, r: [HttpRange { start: 0, length: 10 }] },
    struct { s: string, length: int64, r: [HttpRange] } { s: "bytes=15-,0-5", length: 10, r: [HttpRange { start: 0, length: 6 }] },
    struct { s: string, length: int64, r: [HttpRange] } { s: "bytes=1-2,5-", length: 10, r: [HttpRange { start: 1, length: 2 }, HttpRange { start: 5, length: 5 }] },
    struct { s: string, length: int64, r: [HttpRange] } { s: "bytes=-2 , 7-", length: 11, r: [HttpRange { start: 9, length: 2 }, HttpRange { start: 7, length: 4 }] },
    struct { s: string, length: int64, r: [HttpRange] } { s: "bytes=0-0 ,2-2, 7-", length: 11, r: [HttpRange { start: 0, length: 1 }, HttpRange { start: 2, length: 1 }, HttpRange { start: 7, length: 4 }] },
    struct { s: string, length: int64, r: [HttpRange] } { s: "bytes=-5", length: 10, r: [HttpRange { start: 5, length: 5 }] },
    struct { s: string, length: int64, r: [HttpRange] } { s: "bytes=-15", length: 10, r: [HttpRange { start: 0, length: 10 }] },
    struct { s: string, length: int64, r: [HttpRange] } { s: "bytes=0-499", length: 10000, r: [HttpRange { start: 0, length: 500 }] },
    struct { s: string, length: int64, r: [HttpRange] } { s: "bytes=500-999", length: 10000, r: [HttpRange { start: 500, length: 500 }] },
    struct { s: string, length: int64, r: [HttpRange] } { s: "bytes=-500", length: 10000, r: [HttpRange { start: 9500, length: 500 }] },
    struct { s: string, length: int64, r: [HttpRange] } { s: "bytes=9500-", length: 10000, r: [HttpRange { start: 9500, length: 500 }] },
    struct { s: string, length: int64, r: [HttpRange] } { s: "bytes=0-0,-1", length: 10000, r: [HttpRange { start: 0, length: 1 }, HttpRange { start: 9999, length: 1 }] },
    struct { s: string, length: int64, r: [HttpRange] } { s: "bytes=500-600,601-999", length: 10000, r: [HttpRange { start: 500, length: 101 }, HttpRange { start: 601, length: 399 }] },
    struct { s: string, length: int64, r: [HttpRange] } { s: "bytes=500-700,601-999", length: 10000, r: [HttpRange { start: 500, length: 201 }, HttpRange { start: 601, length: 399 }] },
    struct { s: string, length: int64, r: [HttpRange] } { s: "bytes=   1 -2   ,  4- 5, 7 - 8 , ,,", length: 11, r: [HttpRange { start: 1, length: 2 }, HttpRange { start: 4, length: 2 }, HttpRange { start: 7, length: 2 }] }
]

export function test_parse_range(mutable t: &testing::T) {
    for test in parse_range_tests {
        let r = test.r
        let (ranges, err) = parse_range(test.s, test.length)
        if err != nil and r != nil {
            t.errorf("parseRange(%q) returned error %q", test.s, err)
        }
        if ranges.length() != r.length() {
            t.errorf("len(parseRange(%q)) = %d, want %d", test.s, ranges.length(), r.length())
            continue
        }
        for i in 0..<r.length() {
            if ranges[i].start != r[i].start {
                t.errorf("parseRange(%q)[%d].start = %d, want %d", test.s, i, ranges[i].start, r[i].start)
            }
            if ranges[i].length != r[i].length {
                t.errorf("parseRange(%q)[%d].length = %d, want %d", test.s, i, ranges[i].length, r[i].length)
            }
        }
    }
}

export function test_parse_range_limit(mutable t: &testing::T) {
    for tc in (([struct { name: string, godebug: string, num_ranges: integer, want: integer, want_non_def: boolean }]) { struct { name: string, godebug: string, num_ranges: integer, want: integer, want_non_def: boolean } { name: "default limit not exceeded", num_ranges: DEFAULT_MAX_CONTENT_RANGES, want: DEFAULT_MAX_CONTENT_RANGES }, struct { name: string, godebug: string, num_ranges: integer, want: integer, want_non_def: boolean } { name: "default limit exceeded", num_ranges: DEFAULT_MAX_CONTENT_RANGES + 1, want: 0 }, struct { name: string, godebug: string, num_ranges: integer, want: integer, want_non_def: boolean } {
        name: "small limit exceeded",
        godebug: "httpservecontentmaxranges=10",
        num_ranges: 11,
        want: 0,
        want_non_def: true,
    }, struct { name: string, godebug: string, num_ranges: integer, want: integer, want_non_def: boolean } {
        name: "small limit not exceeded",
        godebug: "httpservecontentmaxranges=10",
        num_ranges: 10,
        want: 10,
    }, struct { name: string, godebug: string, num_ranges: integer, want: integer, want_non_def: boolean } {
        name: "disabled limit",
        godebug: "httpservecontentmaxranges=0",
        num_ranges: 2 * DEFAULT_MAX_CONTENT_RANGES,
        want: 2 * DEFAULT_MAX_CONTENT_RANGES,
        want_non_def: true,
    }, struct { name: string, godebug: string, num_ranges: integer, want: integer, want_non_def: boolean } {
        name: "large limit exceeded",
        godebug: "httpservecontentmaxranges=300",
        num_ranges: 301,
        want: 0,
    }, struct { name: string, godebug: string, num_ranges: integer, want: integer, want_non_def: boolean } {
        name: "large limit not exceeded",
        godebug: "httpservecontentmaxranges=300",
        num_ranges: 300,
        want: 300,
        want_non_def: true,
    }, struct { name: string, godebug: string, num_ranges: integer, want: integer, want_non_def: boolean } {
        name: "large limit not exceeded by small input",
        godebug: "httpservecontentmaxranges=300",
        num_ranges: 10,
        want: 10,
    }, struct { name: string, godebug: string, num_ranges: integer, want: integer, want_non_def: boolean } {
        name: "invalid limit negative",
        godebug: "httpservecontentmaxranges=-5",
        num_ranges: DEFAULT_MAX_CONTENT_RANGES + 1,
        want: 0,
    }, struct { name: string, godebug: string, num_ranges: integer, want: integer, want_non_def: boolean } {
        name: "invalid limit non-numeric",
        godebug: "httpservecontentmaxranges=abc",
        num_ranges: DEFAULT_MAX_CONTENT_RANGES + 1,
        want: 0,
    } }) {
        t.run(tc.name, function(mutable t: &testing::T) {
            t.setenv("GODEBUG", tc.godebug)
            let mutable m: [metrics::Sample; 1] = ([metrics::Sample; 1])::zero()
            m[0].name = "/godebug/non-default-behavior/httpservecontentmaxranges:events"
            metrics::read(m[..])
            let before = m[0].value.uint64()
            let range_header = "bytes=" + strings::repeat("0-0,", tc.num_ranges - 1) + "0-0"
            let (ranges, err) = parse_range(range_header, 10_000_000)
            if err != nil {
                t.fatalf("parseRange(%q): %v", range_header, err)
            }
            {
                let got = ranges.length()
                if got != tc.want {
                    t.errorf("len(ranges) = %v, want %v", got, tc.want)
                }
            }
            metrics::read(m[..])
            let after = m[0].value.uint64()
            if tc.want_non_def and after <= before {
                t.errorf("metric did not increment: before=%d, after=%d", before, after)
            } else if not tc.want_non_def and after != before {
                t.errorf("metric unexpectedly incremented: before=%d, after=%d", before, after)
            }
        })
    }
}

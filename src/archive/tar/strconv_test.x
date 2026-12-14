// Copyright 2016 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// Translated from go1.27.5 src/archive/tar/strconv_test.go
module tar

import math
import strings
import testing
import time

export function test_fits_in_base256(mutable t: &testing::T) {
    let vectors: [struct { in: int64, width: integer, ok: boolean }] = [
        struct { in: int64, width: integer, ok: boolean } { in: +1, width: 8, ok: true },
        struct { in: int64, width: integer, ok: boolean } { in: 0, width: 8, ok: true },
        struct { in: int64, width: integer, ok: boolean } { in: -1, width: 8, ok: true },
        struct { in: int64, width: integer, ok: boolean } { in: 1 << 56, width: 8, ok: false },
        struct { in: int64, width: integer, ok: boolean } { in: (1 << 56) - 1, width: 8, ok: true },
        struct { in: int64, width: integer, ok: boolean } { in: -1 << 56, width: 8, ok: true },
        struct { in: int64, width: integer, ok: boolean } { in: (-1 << 56) - 1, width: 8, ok: false },
        struct { in: int64, width: integer, ok: boolean } { in: 121654, width: 8, ok: true },
        struct { in: int64, width: integer, ok: boolean } { in: -9849849, width: 8, ok: true },
        struct { in: int64, width: integer, ok: boolean } { in: math::MAX_INT64, width: 9, ok: true },
        struct { in: int64, width: integer, ok: boolean } { in: 0, width: 9, ok: true },
        struct { in: int64, width: integer, ok: boolean } { in: math::MIN_INT64, width: 9, ok: true },
        struct { in: int64, width: integer, ok: boolean } { in: math::MAX_INT64, width: 12, ok: true },
        struct { in: int64, width: integer, ok: boolean } { in: 0, width: 12, ok: true },
        struct { in: int64, width: integer, ok: boolean } { in: math::MIN_INT64, width: 12, ok: true }
    ]
    for v in vectors {
        let ok = fits_in_base256(v.width, v.in)
        if ok != v.ok {
            t.common.errorf("fitsInBase256(%d, %d): got %v, want %v", v.in, v.width, ok, v.ok)
        }
    }
}

export function test_parse_numeric(mutable t: &testing::T) {
    let vectors: [struct { in: string, want: int64, ok: boolean }] = [
        struct { in: string, want: int64, ok: boolean } { in: "", want: 0, ok: true },
        struct { in: string, want: int64, ok: boolean } { in: "\x80", want: 0, ok: true },
        struct { in: string, want: int64, ok: boolean } { in: "\x80\x00", want: 0, ok: true },
        struct { in: string, want: int64, ok: boolean } { in: "\x80\x00\x00", want: 0, ok: true },
        struct { in: string, want: int64, ok: boolean } { in: "\xbf", want: (1 << 6) - 1, ok: true },
        struct { in: string, want: int64, ok: boolean } { in: "\xbf\xff", want: (1 << 14) - 1, ok: true },
        struct { in: string, want: int64, ok: boolean } { in: "\xbf\xff\xff", want: (1 << 22) - 1, ok: true },
        struct { in: string, want: int64, ok: boolean } { in: "\xff", want: -1, ok: true },
        struct { in: string, want: int64, ok: boolean } { in: "\xff\xff", want: -1, ok: true },
        struct { in: string, want: int64, ok: boolean } { in: "\xff\xff\xff", want: -1, ok: true },
        struct { in: string, want: int64, ok: boolean } { in: "\xc0", want: -1 * (1 << 6), ok: true },
        struct { in: string, want: int64, ok: boolean } { in: "\xc0\x00", want: -1 * (1 << 14), ok: true },
        struct { in: string, want: int64, ok: boolean } { in: "\xc0\x00\x00", want: -1 * (1 << 22), ok: true },
        struct { in: string, want: int64, ok: boolean } { in: "\x87\x76\xa2\x22\xeb\x8a\x72\x61", want: 537795476381659745, ok: true },
        struct { in: string, want: int64, ok: boolean } { in: "\x80\x00\x00\x00\x07\x76\xa2\x22\xeb\x8a\x72\x61", want: 537795476381659745, ok: true },
        struct { in: string, want: int64, ok: boolean } { in: "\xf7\x76\xa2\x22\xeb\x8a\x72\x61", want: -615126028225187231, ok: true },
        struct { in: string, want: int64, ok: boolean } { in: "\xff\xff\xff\xff\xf7\x76\xa2\x22\xeb\x8a\x72\x61", want: -615126028225187231, ok: true },
        struct { in: string, want: int64, ok: boolean } { in: "\x80\x7f\xff\xff\xff\xff\xff\xff\xff", want: math::MAX_INT64, ok: true },
        struct { in: string, want: int64, ok: boolean } { in: "\x80\x80\x00\x00\x00\x00\x00\x00\x00", want: 0, ok: false },
        struct { in: string, want: int64, ok: boolean } { in: "\xff\x80\x00\x00\x00\x00\x00\x00\x00", want: math::MIN_INT64, ok: true },
        struct { in: string, want: int64, ok: boolean } { in: "\xff\x7f\xff\xff\xff\xff\xff\xff\xff", want: 0, ok: false },
        struct { in: string, want: int64, ok: boolean } { in: "\xf5\xec\xd1\xc7\x7e\x5f\x26\x48\x81\x9f\x8f\x9b", want: 0, ok: false },
        struct { in: string, want: int64, ok: boolean } { in: "0000000\x00", want: 0, ok: true },
        struct { in: string, want: int64, ok: boolean } { in: " \x0000000\x00", want: 0, ok: true },
        struct { in: string, want: int64, ok: boolean } { in: " \x0000003\x00", want: 3, ok: true },
        struct { in: string, want: int64, ok: boolean } { in: "00000000227\x00", want: 0o227, ok: true },
        struct { in: string, want: int64, ok: boolean } { in: "032033\x00 ", want: 0o32033, ok: true },
        struct { in: string, want: int64, ok: boolean } { in: "320330\x00 ", want: 0o320330, ok: true },
        struct { in: string, want: int64, ok: boolean } { in: "0000660\x00 ", want: 0o660, ok: true },
        struct { in: string, want: int64, ok: boolean } { in: "\x00 0000660\x00 ", want: 0o660, ok: true },
        struct { in: string, want: int64, ok: boolean } { in: "0123456789abcdef", want: 0, ok: false },
        struct { in: string, want: int64, ok: boolean } { in: "0123456789\x00abcdef", want: 0, ok: false },
        struct { in: string, want: int64, ok: boolean } { in: "01234567\x0089abcdef", want: 342391, ok: true },
        struct { in: string, want: int64, ok: boolean } { in: "0123\x7e\x5f\x264123", want: 0, ok: false }
    ]
    for v in vectors {
        let mutable p = Parser {}
        let got = p.parse_numeric(v.in as [byte])
        let ok = p.err == nil
        if ok != v.ok {
            if v.ok {
                t.common.errorf("parseNumeric(%q): got parsing failure, want success", v.in)
            } else {
                t.common.errorf("parseNumeric(%q): got parsing success, want failure", v.in)
            }
        }
        if ok and got != v.want {
            t.common.errorf("parseNumeric(%q): got %d, want %d", v.in, got, v.want)
        }
    }
}

export function test_format_numeric(mutable t: &testing::T) {
    let vectors: [struct { in: int64, want: string, ok: boolean }] = [
        struct { in: int64, want: string, ok: boolean } { in: 0, want: "0\x00", ok: true },
        struct { in: int64, want: string, ok: boolean } { in: 7, want: "7\x00", ok: true },
        struct { in: int64, want: string, ok: boolean } { in: 8, want: "\x80\x08", ok: true },
        struct { in: int64, want: string, ok: boolean } { in: 0o77, want: "77\x00", ok: true },
        struct { in: int64, want: string, ok: boolean } { in: 0o100, want: "\x80\x00\x40", ok: true },
        struct { in: int64, want: string, ok: boolean } { in: 0, want: "0000000\x00", ok: true },
        struct { in: int64, want: string, ok: boolean } { in: 0o123, want: "0000123\x00", ok: true },
        struct { in: int64, want: string, ok: boolean } { in: 0o7654321, want: "7654321\x00", ok: true },
        struct { in: int64, want: string, ok: boolean } { in: 0o7777777, want: "7777777\x00", ok: true },
        struct { in: int64, want: string, ok: boolean } { in: 0o10000000, want: "\x80\x00\x00\x00\x00\x20\x00\x00", ok: true },
        struct { in: int64, want: string, ok: boolean } { in: 0, want: "00000000000\x00", ok: true },
        struct { in: int64, want: string, ok: boolean } { in: 0o00001234567, want: "00001234567\x00", ok: true },
        struct { in: int64, want: string, ok: boolean } { in: 0o76543210321, want: "76543210321\x00", ok: true },
        struct { in: int64, want: string, ok: boolean } { in: 0o12345670123, want: "12345670123\x00", ok: true },
        struct { in: int64, want: string, ok: boolean } { in: 0o77777777777, want: "77777777777\x00", ok: true },
        struct { in: int64, want: string, ok: boolean } { in: 0o100000000000, want: "\x80\x00\x00\x00\x00\x00\x00\x02\x00\x00\x00\x00", ok: true },
        struct { in: int64, want: string, ok: boolean } { in: math::MAX_INT64, want: "777777777777777777777\x00", ok: true },
        struct { in: int64, want: string, ok: boolean } { in: -1, want: "\xff", ok: true },
        struct { in: int64, want: string, ok: boolean } { in: -1, want: "\xff\xff", ok: true },
        struct { in: int64, want: string, ok: boolean } { in: -1, want: "\xff\xff\xff", ok: true },
        struct { in: int64, want: string, ok: boolean } { in: 1 << 0, want: "0", ok: false },
        struct { in: int64, want: string, ok: boolean } { in: (1 << 8) - 1, want: "\x80\xff", ok: true },
        struct { in: int64, want: string, ok: boolean } { in: 1 << 8, want: "0\x00", ok: false },
        struct { in: int64, want: string, ok: boolean } { in: (1 << 16) - 1, want: "\x80\xff\xff", ok: true },
        struct { in: int64, want: string, ok: boolean } { in: 1 << 16, want: "00\x00", ok: false },
        struct { in: int64, want: string, ok: boolean } { in: -1 * (1 << 0), want: "\xff", ok: true },
        struct { in: int64, want: string, ok: boolean } { in: -1 * (1 << 0) - 1, want: "0", ok: false },
        struct { in: int64, want: string, ok: boolean } { in: -1 * (1 << 8), want: "\xff\x00", ok: true },
        struct { in: int64, want: string, ok: boolean } { in: -1 * (1 << 8) - 1, want: "0\x00", ok: false },
        struct { in: int64, want: string, ok: boolean } { in: -1 * (1 << 16), want: "\xff\x00\x00", ok: true },
        struct { in: int64, want: string, ok: boolean } { in: -1 * (1 << 16) - 1, want: "00\x00", ok: false },
        struct { in: int64, want: string, ok: boolean } { in: 537795476381659745, want: "0000000\x00", ok: false },
        struct { in: int64, want: string, ok: boolean } { in: 537795476381659745, want: "\x80\x00\x00\x00\x07\x76\xa2\x22\xeb\x8a\x72\x61", ok: true },
        struct { in: int64, want: string, ok: boolean } { in: -615126028225187231, want: "0000000\x00", ok: false },
        struct { in: int64, want: string, ok: boolean } { in: -615126028225187231, want: "\xff\xff\xff\xff\xf7\x76\xa2\x22\xeb\x8a\x72\x61", ok: true },
        struct { in: int64, want: string, ok: boolean } { in: math::MAX_INT64, want: "0000000\x00", ok: false },
        struct { in: int64, want: string, ok: boolean } { in: math::MAX_INT64, want: "\x80\x00\x00\x00\x7f\xff\xff\xff\xff\xff\xff\xff", ok: true },
        struct { in: int64, want: string, ok: boolean } { in: math::MIN_INT64, want: "0000000\x00", ok: false },
        struct { in: int64, want: string, ok: boolean } { in: math::MIN_INT64, want: "\xff\xff\xff\xff\x80\x00\x00\x00\x00\x00\x00\x00", ok: true },
        struct { in: int64, want: string, ok: boolean } { in: math::MAX_INT64, want: "\x80\x7f\xff\xff\xff\xff\xff\xff\xff", ok: true },
        struct { in: int64, want: string, ok: boolean } { in: math::MIN_INT64, want: "\xff\x80\x00\x00\x00\x00\x00\x00\x00", ok: true }
    ]
    for v in vectors {
        let mutable f = Formatter {}
        let got = ([byte])::with_length(v.want.length())
        f.format_numeric(got, v.in)
        let ok = f.err == nil
        if ok != v.ok {
            if v.ok {
                t.common.errorf("formatNumeric(%d): got formatting failure, want success", v.in)
            } else {
                t.common.errorf("formatNumeric(%d): got formatting success, want failure", v.in)
            }
        }
        if got as string != v.want {
            t.common.errorf("formatNumeric(%d): got %q, want %q", v.in, got, v.want)
        }
    }
}

export function test_fits_in_octal(mutable t: &testing::T) {
    let vectors: [struct { input: int64, width: integer, ok: boolean }] = [
        struct { input: int64, width: integer, ok: boolean } { input: -1, width: 1, ok: false },
        struct { input: int64, width: integer, ok: boolean } { input: -1, width: 2, ok: false },
        struct { input: int64, width: integer, ok: boolean } { input: -1, width: 3, ok: false },
        struct { input: int64, width: integer, ok: boolean } { input: 0, width: 1, ok: true },
        struct { input: int64, width: integer, ok: boolean } { input: 0 + 1, width: 1, ok: false },
        struct { input: int64, width: integer, ok: boolean } { input: 0, width: 2, ok: true },
        struct { input: int64, width: integer, ok: boolean } { input: 0o7, width: 2, ok: true },
        struct { input: int64, width: integer, ok: boolean } { input: 0o7 + 1, width: 2, ok: false },
        struct { input: int64, width: integer, ok: boolean } { input: 0, width: 4, ok: true },
        struct { input: int64, width: integer, ok: boolean } { input: 0o777, width: 4, ok: true },
        struct { input: int64, width: integer, ok: boolean } { input: 0o777 + 1, width: 4, ok: false },
        struct { input: int64, width: integer, ok: boolean } { input: 0, width: 8, ok: true },
        struct { input: int64, width: integer, ok: boolean } { input: 0o7777777, width: 8, ok: true },
        struct { input: int64, width: integer, ok: boolean } { input: 0o7777777 + 1, width: 8, ok: false },
        struct { input: int64, width: integer, ok: boolean } { input: 0, width: 12, ok: true },
        struct { input: int64, width: integer, ok: boolean } { input: 0o77777777777, width: 12, ok: true },
        struct { input: int64, width: integer, ok: boolean } { input: 0o77777777777 + 1, width: 12, ok: false },
        struct { input: int64, width: integer, ok: boolean } { input: math::MAX_INT64, width: 22, ok: true },
        struct { input: int64, width: integer, ok: boolean } { input: 0o12345670123, width: 12, ok: true },
        struct { input: int64, width: integer, ok: boolean } { input: 0o1564164, width: 12, ok: true },
        struct { input: int64, width: integer, ok: boolean } { input: -0o12345670123, width: 12, ok: false },
        struct { input: int64, width: integer, ok: boolean } { input: -0o1564164, width: 12, ok: false },
        struct { input: int64, width: integer, ok: boolean } { input: -1564164, width: 30, ok: false }
    ]
    for v in vectors {
        let ok = fits_in_octal(v.width, v.input)
        if ok != v.ok {
            t.common.errorf("checkOctal(%d, %d): got %v, want %v", v.input, v.width, ok, v.ok)
        }
    }
}

export function test_parse_pax_time(mutable t: &testing::T) {
    let vectors: [struct { in: string, want: time::Time, ok: boolean }] = [
        struct { in: string, want: time::Time, ok: boolean } { in: "1350244992.023960108", want: time::unix(1350244992, 23960108), ok: true },
        struct { in: string, want: time::Time, ok: boolean } { in: "1350244992.02396010", want: time::unix(1350244992, 23960100), ok: true },
        struct { in: string, want: time::Time, ok: boolean } { in: "1350244992.0239601089", want: time::unix(1350244992, 23960108), ok: true },
        struct { in: string, want: time::Time, ok: boolean } { in: "1350244992.3", want: time::unix(1350244992, 300000000), ok: true },
        struct { in: string, want: time::Time, ok: boolean } { in: "1350244992", want: time::unix(1350244992, 0), ok: true },
        struct { in: string, want: time::Time, ok: boolean } { in: "-1.000000001", want: time::unix(-1, -1e0 + 0e0), ok: true },
        struct { in: string, want: time::Time, ok: boolean } { in: "-1.000001", want: time::unix(-1, -1e3 + 0e0), ok: true },
        struct { in: string, want: time::Time, ok: boolean } { in: "-1.001000", want: time::unix(-1, -1e6 + 0e0), ok: true },
        struct { in: string, want: time::Time, ok: boolean } { in: "-1", want: time::unix(-1, -0e0 + 0e0), ok: true },
        struct { in: string, want: time::Time, ok: boolean } { in: "-1.999000", want: time::unix(-1, -1e9 + 1e6), ok: true },
        struct { in: string, want: time::Time, ok: boolean } { in: "-1.999999", want: time::unix(-1, -1e9 + 1e3), ok: true },
        struct { in: string, want: time::Time, ok: boolean } { in: "-1.999999999", want: time::unix(-1, -1e9 + 1e0), ok: true },
        struct { in: string, want: time::Time, ok: boolean } { in: "0.000000001", want: time::unix(0, 1e0 + 0e0), ok: true },
        struct { in: string, want: time::Time, ok: boolean } { in: "0.000001", want: time::unix(0, 1e3 + 0e0), ok: true },
        struct { in: string, want: time::Time, ok: boolean } { in: "0.001000", want: time::unix(0, 1e6 + 0e0), ok: true },
        struct { in: string, want: time::Time, ok: boolean } { in: "0", want: time::unix(0, 0e0), ok: true },
        struct { in: string, want: time::Time, ok: boolean } { in: "0.999000", want: time::unix(0, 1e9 - 1e6), ok: true },
        struct { in: string, want: time::Time, ok: boolean } { in: "0.999999", want: time::unix(0, 1e9 - 1e3), ok: true },
        struct { in: string, want: time::Time, ok: boolean } { in: "0.999999999", want: time::unix(0, 1e9 - 1e0), ok: true },
        struct { in: string, want: time::Time, ok: boolean } { in: "1.000000001", want: time::unix(+1, +1e0 - 0e0), ok: true },
        struct { in: string, want: time::Time, ok: boolean } { in: "1.000001", want: time::unix(+1, +1e3 - 0e0), ok: true },
        struct { in: string, want: time::Time, ok: boolean } { in: "1.001000", want: time::unix(+1, +1e6 - 0e0), ok: true },
        struct { in: string, want: time::Time, ok: boolean } { in: "1", want: time::unix(+1, +0e0 - 0e0), ok: true },
        struct { in: string, want: time::Time, ok: boolean } { in: "1.999000", want: time::unix(+1, +1e9 - 1e6), ok: true },
        struct { in: string, want: time::Time, ok: boolean } { in: "1.999999", want: time::unix(+1, +1e9 - 1e3), ok: true },
        struct { in: string, want: time::Time, ok: boolean } { in: "1.999999999", want: time::unix(+1, +1e9 - 1e0), ok: true },
        struct { in: string, want: time::Time, ok: boolean } { in: "-1350244992.023960108", want: time::unix(-1350244992, -23960108), ok: true },
        struct { in: string, want: time::Time, ok: boolean } { in: "-1350244992.02396010", want: time::unix(-1350244992, -23960100), ok: true },
        struct { in: string, want: time::Time, ok: boolean } { in: "-1350244992.0239601089", want: time::unix(-1350244992, -23960108), ok: true },
        struct { in: string, want: time::Time, ok: boolean } { in: "-1350244992.3", want: time::unix(-1350244992, -300000000), ok: true },
        struct { in: string, want: time::Time, ok: boolean } { in: "-1350244992", want: time::unix(-1350244992, 0), ok: true },
        struct { in: string, want: time::Time, ok: boolean } { in: "", want: time::Time {}, ok: false },
        struct { in: string, want: time::Time, ok: boolean } { in: "0", want: time::unix(0, 0), ok: true },
        struct { in: string, want: time::Time, ok: boolean } { in: "1.", want: time::unix(1, 0), ok: true },
        struct { in: string, want: time::Time, ok: boolean } { in: "0.0", want: time::unix(0, 0), ok: true },
        struct { in: string, want: time::Time, ok: boolean } { in: ".5", want: time::Time {}, ok: false },
        struct { in: string, want: time::Time, ok: boolean } { in: "-1.3", want: time::unix(-1, -3e8), ok: true },
        struct { in: string, want: time::Time, ok: boolean } { in: "-1.0", want: time::unix(-1, -0e0), ok: true },
        struct { in: string, want: time::Time, ok: boolean } { in: "-0.0", want: time::unix(-0, -0e0), ok: true },
        struct { in: string, want: time::Time, ok: boolean } { in: "-0.1", want: time::unix(-0, -1e8), ok: true },
        struct { in: string, want: time::Time, ok: boolean } { in: "-0.01", want: time::unix(-0, -1e7), ok: true },
        struct { in: string, want: time::Time, ok: boolean } { in: "-0.99", want: time::unix(-0, -99e7), ok: true },
        struct { in: string, want: time::Time, ok: boolean } { in: "-0.98", want: time::unix(-0, -98e7), ok: true },
        struct { in: string, want: time::Time, ok: boolean } { in: "-1.1", want: time::unix(-1, -1e8), ok: true },
        struct { in: string, want: time::Time, ok: boolean } { in: "-1.01", want: time::unix(-1, -1e7), ok: true },
        struct { in: string, want: time::Time, ok: boolean } { in: "-2.99", want: time::unix(-2, -99e7), ok: true },
        struct { in: string, want: time::Time, ok: boolean } { in: "-5.98", want: time::unix(-5, -98e7), ok: true },
        struct { in: string, want: time::Time, ok: boolean } { in: "-", want: time::Time {}, ok: false },
        struct { in: string, want: time::Time, ok: boolean } { in: "+", want: time::Time {}, ok: false },
        struct { in: string, want: time::Time, ok: boolean } { in: "-1.-1", want: time::Time {}, ok: false },
        struct { in: string, want: time::Time, ok: boolean } { in: "99999999999999999999999999999999999999999999999", want: time::Time {}, ok: false },
        struct { in: string, want: time::Time, ok: boolean } { in: "0.123456789abcdef", want: time::Time {}, ok: false },
        struct { in: string, want: time::Time, ok: boolean } { in: "foo", want: time::Time {}, ok: false },
        struct { in: string, want: time::Time, ok: boolean } { in: "\x00", want: time::Time {}, ok: false },
        struct { in: string, want: time::Time, ok: boolean } { in: "𝟵𝟴𝟳𝟲𝟱.𝟰𝟯𝟮𝟭𝟬", want: time::Time {}, ok: false },
        struct { in: string, want: time::Time, ok: boolean } { in: "98765﹒43210", want: time::Time {}, ok: false }
    ]
    for v in vectors {
        let (ts, err) = parse_pax_time(v.in)
        let ok = err == nil
        if v.ok != ok {
            if v.ok {
                t.common.errorf("parsePAXTime(%q): got parsing failure, want success", v.in)
            } else {
                t.common.errorf("parsePAXTime(%q): got parsing success, want failure", v.in)
            }
        }
        if ok and not ts.equal(v.want) {
            t.common.errorf("parsePAXTime(%q): got (%ds %dns), want (%ds %dns)", v.in, ts.unix(), ts.nanosecond(), v.want.unix(), v.want.nanosecond())
        }
    }
}

export function test_format_pax_time(mutable t: &testing::T) {
    let vectors: [struct { sec: int64, nsec: int64, want: string }] = [
        struct { sec: int64, nsec: int64, want: string } { sec: 1350244992, nsec: 0, want: "1350244992" },
        struct { sec: int64, nsec: int64, want: string } { sec: 1350244992, nsec: 300000000, want: "1350244992.3" },
        struct { sec: int64, nsec: int64, want: string } { sec: 1350244992, nsec: 23960100, want: "1350244992.0239601" },
        struct { sec: int64, nsec: int64, want: string } { sec: 1350244992, nsec: 23960108, want: "1350244992.023960108" },
        struct { sec: int64, nsec: int64, want: string } { sec: +1, nsec: +1e9 - 1e0, want: "1.999999999" },
        struct { sec: int64, nsec: int64, want: string } { sec: +1, nsec: +1e9 - 1e3, want: "1.999999" },
        struct { sec: int64, nsec: int64, want: string } { sec: +1, nsec: +1e9 - 1e6, want: "1.999" },
        struct { sec: int64, nsec: int64, want: string } { sec: +1, nsec: +0e0 - 0e0, want: "1" },
        struct { sec: int64, nsec: int64, want: string } { sec: +1, nsec: +1e6 - 0e0, want: "1.001" },
        struct { sec: int64, nsec: int64, want: string } { sec: +1, nsec: +1e3 - 0e0, want: "1.000001" },
        struct { sec: int64, nsec: int64, want: string } { sec: +1, nsec: +1e0 - 0e0, want: "1.000000001" },
        struct { sec: int64, nsec: int64, want: string } { sec: 0, nsec: 1e9 - 1e0, want: "0.999999999" },
        struct { sec: int64, nsec: int64, want: string } { sec: 0, nsec: 1e9 - 1e3, want: "0.999999" },
        struct { sec: int64, nsec: int64, want: string } { sec: 0, nsec: 1e9 - 1e6, want: "0.999" },
        struct { sec: int64, nsec: int64, want: string } { sec: 0, nsec: 0e0, want: "0" },
        struct { sec: int64, nsec: int64, want: string } { sec: 0, nsec: 1e6 + 0e0, want: "0.001" },
        struct { sec: int64, nsec: int64, want: string } { sec: 0, nsec: 1e3 + 0e0, want: "0.000001" },
        struct { sec: int64, nsec: int64, want: string } { sec: 0, nsec: 1e0 + 0e0, want: "0.000000001" },
        struct { sec: int64, nsec: int64, want: string } { sec: -1, nsec: -1e9 + 1e0, want: "-1.999999999" },
        struct { sec: int64, nsec: int64, want: string } { sec: -1, nsec: -1e9 + 1e3, want: "-1.999999" },
        struct { sec: int64, nsec: int64, want: string } { sec: -1, nsec: -1e9 + 1e6, want: "-1.999" },
        struct { sec: int64, nsec: int64, want: string } { sec: -1, nsec: -0e0 + 0e0, want: "-1" },
        struct { sec: int64, nsec: int64, want: string } { sec: -1, nsec: -1e6 + 0e0, want: "-1.001" },
        struct { sec: int64, nsec: int64, want: string } { sec: -1, nsec: -1e3 + 0e0, want: "-1.000001" },
        struct { sec: int64, nsec: int64, want: string } { sec: -1, nsec: -1e0 + 0e0, want: "-1.000000001" },
        struct { sec: int64, nsec: int64, want: string } { sec: -1350244992, nsec: 0, want: "-1350244992" },
        struct { sec: int64, nsec: int64, want: string } { sec: -1350244992, nsec: -300000000, want: "-1350244992.3" },
        struct { sec: int64, nsec: int64, want: string } { sec: -1350244992, nsec: -23960100, want: "-1350244992.0239601" },
        struct { sec: int64, nsec: int64, want: string } { sec: -1350244992, nsec: -23960108, want: "-1350244992.023960108" }
    ]
    for v in vectors {
        let got = format_pax_time(time::unix(v.sec, v.nsec))
        if got != v.want {
            t.common.errorf("formatPAXTime(%ds, %dns): got %q, want %q", v.sec, v.nsec, got, v.want)
        }
    }
}

export function test_parse_pax_record(mutable t: &testing::T) {
    let med_name = strings::repeat("CD", 50)
    let long_name = strings::repeat("AB", 100)
    let vectors: [struct { in: string, want_res: string, want_key: string, want_val: string, ok: boolean }] = [struct { in: string, want_res: string, want_key: string, want_val: string, ok: boolean } {
        in: "6 k=v\n\n",
        want_res: "\n",
        want_key: "k",
        want_val: "v",
        ok: true,
    }, struct { in: string, want_res: string, want_key: string, want_val: string, ok: boolean } {
        in: "19 path=/etc/hosts\n",
        want_res: "",
        want_key: "path",
        want_val: "/etc/hosts",
        ok: true,
    }, struct { in: string, want_res: string, want_key: string, want_val: string, ok: boolean } {
        in: "210 path=" + long_name + "\nabc",
        want_res: "abc",
        want_key: "path",
        want_val: long_name,
        ok: true,
    }, struct { in: string, want_res: string, want_key: string, want_val: string, ok: boolean } {
        in: "110 path=" + med_name + "\n",
        want_res: "",
        want_key: "path",
        want_val: med_name,
        ok: true,
    }, struct { in: string, want_res: string, want_key: string, want_val: string, ok: boolean } {
        in: "9 foo=ba\n",
        want_res: "",
        want_key: "foo",
        want_val: "ba",
        ok: true,
    }, struct { in: string, want_res: string, want_key: string, want_val: string, ok: boolean } {
        in: "11 foo=bar\n\x00",
        want_res: "\x00",
        want_key: "foo",
        want_val: "bar",
        ok: true,
    }, struct { in: string, want_res: string, want_key: string, want_val: string, ok: boolean } {
        in: "18 foo=b=\nar=\n==\x00\n",
        want_res: "",
        want_key: "foo",
        want_val: "b=\nar=\n==\x00",
        ok: true,
    }, struct { in: string, want_res: string, want_key: string, want_val: string, ok: boolean } {
        in: "27 foo=hello9 foo=ba\nworld\n",
        want_res: "",
        want_key: "foo",
        want_val: "hello9 foo=ba\nworld",
        ok: true,
    }, struct { in: string, want_res: string, want_key: string, want_val: string, ok: boolean } {
        in: "27 ☺☻☹=日a本b語ç\nmeow mix",
        want_res: "meow mix",
        want_key: "☺☻☹",
        want_val: "日a本b語ç",
        ok: true,
    }, struct { in: string, want_res: string, want_key: string, want_val: string, ok: boolean } {
        in: "17 \x00hello=\x00world\n",
        want_res: "17 \x00hello=\x00world\n",
        want_key: "",
        want_val: "",
        ok: false,
    }, struct { in: string, want_res: string, want_key: string, want_val: string, ok: boolean } {
        in: "1 k=1\n",
        want_res: "1 k=1\n",
        want_key: "",
        want_val: "",
        ok: false,
    }, struct { in: string, want_res: string, want_key: string, want_val: string, ok: boolean } {
        in: "6 k~1\n",
        want_res: "6 k~1\n",
        want_key: "",
        want_val: "",
        ok: false,
    }, struct { in: string, want_res: string, want_key: string, want_val: string, ok: boolean } {
        in: "6_k=1\n",
        want_res: "6_k=1\n",
        want_key: "",
        want_val: "",
        ok: false,
    }, struct { in: string, want_res: string, want_key: string, want_val: string, ok: boolean } {
        in: "6 k=1 ",
        want_res: "6 k=1 ",
        want_key: "",
        want_val: "",
        ok: false,
    }, struct { in: string, want_res: string, want_key: string, want_val: string, ok: boolean } {
        in: "632 k=1\n",
        want_res: "632 k=1\n",
        want_key: "",
        want_val: "",
        ok: false,
    }, struct { in: string, want_res: string, want_key: string, want_val: string, ok: boolean } {
        in: "16 longkeyname=hahaha\n",
        want_res: "16 longkeyname=hahaha\n",
        want_key: "",
        want_val: "",
        ok: false,
    }, struct { in: string, want_res: string, want_key: string, want_val: string, ok: boolean } {
        in: "3 somelongkey=\n",
        want_res: "3 somelongkey=\n",
        want_key: "",
        want_val: "",
        ok: false,
    }, struct { in: string, want_res: string, want_key: string, want_val: string, ok: boolean } {
        in: "50 tooshort=\n",
        want_res: "50 tooshort=\n",
        want_key: "",
        want_val: "",
        ok: false,
    }, struct { in: string, want_res: string, want_key: string, want_val: string, ok: boolean } {
        in: "0000000000000000000000000000000030 mtime=1432668921.098285006\n30 ctime=2147483649.15163319",
        want_res: "0000000000000000000000000000000030 mtime=1432668921.098285006\n30 ctime=2147483649.15163319",
        want_key: "mtime",
        want_val: "1432668921.098285006",
        ok: false,
    }, struct { in: string, want_res: string, want_key: string, want_val: string, ok: boolean } {
        in: "06 k=v\n",
        want_res: "06 k=v\n",
        want_key: "",
        want_val: "",
        ok: false,
    }, struct { in: string, want_res: string, want_key: string, want_val: string, ok: boolean } {
        in: "00006 k=v\n",
        want_res: "00006 k=v\n",
        want_key: "",
        want_val: "",
        ok: false,
    }, struct { in: string, want_res: string, want_key: string, want_val: string, ok: boolean } {
        in: "000006 k=v\n",
        want_res: "000006 k=v\n",
        want_key: "",
        want_val: "",
        ok: false,
    }, struct { in: string, want_res: string, want_key: string, want_val: string, ok: boolean } {
        in: "000000 k=v\n",
        want_res: "000000 k=v\n",
        want_key: "",
        want_val: "",
        ok: false,
    }, struct { in: string, want_res: string, want_key: string, want_val: string, ok: boolean } {
        in: "0 k=v\n",
        want_res: "0 k=v\n",
        want_key: "",
        want_val: "",
        ok: false,
    }, struct { in: string, want_res: string, want_key: string, want_val: string, ok: boolean } {
        in: "+0000005 x=\n",
        want_res: "+0000005 x=\n",
        want_key: "",
        want_val: "",
        ok: false,
    }]
    for v in vectors {
        let (key, val, res, err) = parse_pax_record(v.in)
        let ok = err == nil
        if ok != v.ok {
            if v.ok {
                t.common.errorf("parsePAXRecord(%q): got parsing failure, want success", v.in)
            } else {
                t.common.errorf("parsePAXRecord(%q): got parsing success, want failure", v.in)
            }
        }
        if v.ok and (key != v.want_key or val != v.want_val) {
            t.common.errorf("parsePAXRecord(%q): got (%q: %q), want (%q: %q)", v.in, key, val, v.want_key, v.want_val)
        }
        if res != v.want_res {
            t.common.errorf("parsePAXRecord(%q): got residual %q, want residual %q", v.in, res, v.want_res)
        }
    }
}

export function test_format_pax_record(mutable t: &testing::T) {
    let med_name = strings::repeat("CD", 50)
    let long_name = strings::repeat("AB", 100)
    let vectors: [struct { in_key: string, in_val: string, want: string, ok: boolean }] = [struct { in_key: string, in_val: string, want: string, ok: boolean } {
        in_key: "k",
        in_val: "v",
        want: "6 k=v\n",
        ok: true,
    }, struct { in_key: string, in_val: string, want: string, ok: boolean } {
        in_key: "path",
        in_val: "/etc/hosts",
        want: "19 path=/etc/hosts\n",
        ok: true,
    }, struct { in_key: string, in_val: string, want: string, ok: boolean } {
        in_key: "path",
        in_val: long_name,
        want: "210 path=" + long_name + "\n",
        ok: true,
    }, struct { in_key: string, in_val: string, want: string, ok: boolean } {
        in_key: "path",
        in_val: med_name,
        want: "110 path=" + med_name + "\n",
        ok: true,
    }, struct { in_key: string, in_val: string, want: string, ok: boolean } {
        in_key: "foo",
        in_val: "ba",
        want: "9 foo=ba\n",
        ok: true,
    }, struct { in_key: string, in_val: string, want: string, ok: boolean } {
        in_key: "foo",
        in_val: "bar",
        want: "11 foo=bar\n",
        ok: true,
    }, struct { in_key: string, in_val: string, want: string, ok: boolean } {
        in_key: "foo",
        in_val: "b=\nar=\n==\x00",
        want: "18 foo=b=\nar=\n==\x00\n",
        ok: true,
    }, struct { in_key: string, in_val: string, want: string, ok: boolean } {
        in_key: "foo",
        in_val: "hello9 foo=ba\nworld",
        want: "27 foo=hello9 foo=ba\nworld\n",
        ok: true,
    }, struct { in_key: string, in_val: string, want: string, ok: boolean } {
        in_key: "☺☻☹",
        in_val: "日a本b語ç",
        want: "27 ☺☻☹=日a本b語ç\n",
        ok: true,
    }, struct { in_key: string, in_val: string, want: string, ok: boolean } {
        in_key: "xhello",
        in_val: "\x00world",
        want: "17 xhello=\x00world\n",
        ok: true,
    }, struct { in_key: string, in_val: string, want: string, ok: boolean } {
        in_key: "path",
        in_val: "null\x00",
        want: "",
        ok: false,
    }, struct { in_key: string, in_val: string, want: string, ok: boolean } {
        in_key: "null\x00",
        in_val: "value",
        want: "",
        ok: false,
    }, struct { in_key: string, in_val: string, want: string, ok: boolean } {
        in_key: PAX_SCHILY_XATTR + "key",
        in_val: "null\x00",
        want: "26 SCHILY.xattr.key=null\x00\n",
        ok: true,
    }]
    for v in vectors {
        let (got, err) = format_pax_record(v.in_key, v.in_val)
        let ok = err == nil
        if ok != v.ok {
            if v.ok {
                t.common.errorf("formatPAXRecord(%q, %q): got format failure, want success", v.in_key, v.in_val)
            } else {
                t.common.errorf("formatPAXRecord(%q, %q): got format success, want failure", v.in_key, v.in_val)
            }
        }
        if got != v.want {
            t.common.errorf("formatPAXRecord(%q, %q): got %q, want %q", v.in_key, v.in_val, got, v.want)
        }
    }
}

export function benchmark_parse_pax_time(mutable b: &testing::B) {
    let tests: [struct { name: string, in: string, want: time::Time, ok: boolean }] = [struct { name: string, in: string, want: time::Time, ok: boolean } {
        name: "NoNanos",
        in: "123456",
        want: time::unix(123456, 0),
        ok: true,
    }, struct { name: string, in: string, want: time::Time, ok: boolean } {
        name: "ExactNanos",
        in: "1.123456789",
        want: time::unix(1, 123456789),
        ok: true,
    }, struct { name: string, in: string, want: time::Time, ok: boolean } {
        name: "WithNanoPadding",
        in: "1.123",
        want: time::unix(1, 123000000),
        ok: true,
    }, struct { name: string, in: string, want: time::Time, ok: boolean } {
        name: "WithNanoTruncate",
        in: "1.123456789123",
        want: time::unix(1, 123456789),
        ok: true,
    }, struct { name: string, in: string, want: time::Time, ok: boolean } {
        name: "TrailingError",
        in: "1.123abc",
        want: time::Time {},
        ok: false,
    }, struct { name: string, in: string, want: time::Time, ok: boolean } {
        name: "LeadingError",
        in: "1.abc123",
        want: time::Time {},
        ok: false,
    }]
    for tt in tests {
        b.run(tt.name, function(mutable b: &testing::B) {
            b.report_allocs()
            while b.loop() {
                let (ts, err) = parse_pax_time(tt.in)
                if (err == nil) != tt.ok {
                    if err != nil {
                        b.common.fatal(err)
                    }
                    b.common.fatal("expected error")
                }
                if not ts.equal(tt.want) {
                    b.common.fatalf("time mismatch: got %v, want %v", ts, tt.want)
                }
            }
        })
    }
}

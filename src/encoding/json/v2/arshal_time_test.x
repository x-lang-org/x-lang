// Copyright 2023 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.
//go:build goexperiment.jsonv2

// Translated from go1.27.5 src/encoding/json/v2/arshal_time_test.go
module json

import errors
import fmt
import math
import strconv
import testing
import time
import encoding.json.internal.jsonwire

function base_label(base: uint64) -> string {
    {
        let log10 = math::log10(base as float)
        if log10 == log10 as int64 as float {
            return fmt::sprintf("1e%d", log10 as integer)
        }
    }
    return fmt::sprint(base)
}

let format_duration_testdata: [struct { td: time::Duration, base10_sec: string, base10_milli: string, base10_micro: string, base10_nano: string, iso8601: string }] = [struct { td: time::Duration, base10_sec: string, base10_milli: string, base10_micro: string, base10_nano: string, iso8601: string } {
    td: math::MAX_INT64,
    base10_sec: "9223372036.854775807",
    base10_milli: "9223372036854.775807",
    base10_micro: "9223372036854775.807",
    base10_nano: "9223372036854775807",
    iso8601: "PT2562047H47M16.854775807S",
}, struct { td: time::Duration, base10_sec: string, base10_milli: string, base10_micro: string, base10_nano: string, iso8601: string } {
    td: 123 * time::HOUR + 4 * time::MINUTE + 56 * time::SECOND,
    base10_sec: "443096",
    base10_milli: "443096000",
    base10_micro: "443096000000",
    base10_nano: "443096000000000",
    iso8601: "PT123H4M56S",
}, struct { td: time::Duration, base10_sec: string, base10_milli: string, base10_micro: string, base10_nano: string, iso8601: string } {
    td: time::HOUR,
    base10_sec: "3600",
    base10_milli: "3600000",
    base10_micro: "3600000000",
    base10_nano: "3600000000000",
    iso8601: "PT1H",
}, struct { td: time::Duration, base10_sec: string, base10_milli: string, base10_micro: string, base10_nano: string, iso8601: string } {
    td: time::MINUTE,
    base10_sec: "60",
    base10_milli: "60000",
    base10_micro: "60000000",
    base10_nano: "60000000000",
    iso8601: "PT1M",
}, struct { td: time::Duration, base10_sec: string, base10_milli: string, base10_micro: string, base10_nano: string, iso8601: string } {
    td: 1e12 + 1e12,
    base10_sec: "2000",
    base10_milli: "2000000",
    base10_micro: "2000000000",
    base10_nano: "2000000000000",
    iso8601: "PT33M20S",
}, struct { td: time::Duration, base10_sec: string, base10_milli: string, base10_micro: string, base10_nano: string, iso8601: string } {
    td: 1e12 + 1e11,
    base10_sec: "1100",
    base10_milli: "1100000",
    base10_micro: "1100000000",
    base10_nano: "1100000000000",
    iso8601: "PT18M20S",
}, struct { td: time::Duration, base10_sec: string, base10_milli: string, base10_micro: string, base10_nano: string, iso8601: string } {
    td: 1e12 + 1e10,
    base10_sec: "1010",
    base10_milli: "1010000",
    base10_micro: "1010000000",
    base10_nano: "1010000000000",
    iso8601: "PT16M50S",
}, struct { td: time::Duration, base10_sec: string, base10_milli: string, base10_micro: string, base10_nano: string, iso8601: string } {
    td: 1e12 + 1e9,
    base10_sec: "1001",
    base10_milli: "1001000",
    base10_micro: "1001000000",
    base10_nano: "1001000000000",
    iso8601: "PT16M41S",
}, struct { td: time::Duration, base10_sec: string, base10_milli: string, base10_micro: string, base10_nano: string, iso8601: string } {
    td: 1e12 + 1e8,
    base10_sec: "1000.1",
    base10_milli: "1000100",
    base10_micro: "1000100000",
    base10_nano: "1000100000000",
    iso8601: "PT16M40.1S",
}, struct { td: time::Duration, base10_sec: string, base10_milli: string, base10_micro: string, base10_nano: string, iso8601: string } {
    td: 1e12 + 1e7,
    base10_sec: "1000.01",
    base10_milli: "1000010",
    base10_micro: "1000010000",
    base10_nano: "1000010000000",
    iso8601: "PT16M40.01S",
}, struct { td: time::Duration, base10_sec: string, base10_milli: string, base10_micro: string, base10_nano: string, iso8601: string } {
    td: 1e12 + 1e6,
    base10_sec: "1000.001",
    base10_milli: "1000001",
    base10_micro: "1000001000",
    base10_nano: "1000001000000",
    iso8601: "PT16M40.001S",
}, struct { td: time::Duration, base10_sec: string, base10_milli: string, base10_micro: string, base10_nano: string, iso8601: string } {
    td: 1e12 + 1e5,
    base10_sec: "1000.0001",
    base10_milli: "1000000.1",
    base10_micro: "1000000100",
    base10_nano: "1000000100000",
    iso8601: "PT16M40.0001S",
}, struct { td: time::Duration, base10_sec: string, base10_milli: string, base10_micro: string, base10_nano: string, iso8601: string } {
    td: 1e12 + 1e4,
    base10_sec: "1000.00001",
    base10_milli: "1000000.01",
    base10_micro: "1000000010",
    base10_nano: "1000000010000",
    iso8601: "PT16M40.00001S",
}, struct { td: time::Duration, base10_sec: string, base10_milli: string, base10_micro: string, base10_nano: string, iso8601: string } {
    td: 1e12 + 1e3,
    base10_sec: "1000.000001",
    base10_milli: "1000000.001",
    base10_micro: "1000000001",
    base10_nano: "1000000001000",
    iso8601: "PT16M40.000001S",
}, struct { td: time::Duration, base10_sec: string, base10_milli: string, base10_micro: string, base10_nano: string, iso8601: string } {
    td: 1e12 + 1e2,
    base10_sec: "1000.0000001",
    base10_milli: "1000000.0001",
    base10_micro: "1000000000.1",
    base10_nano: "1000000000100",
    iso8601: "PT16M40.0000001S",
}, struct { td: time::Duration, base10_sec: string, base10_milli: string, base10_micro: string, base10_nano: string, iso8601: string } {
    td: 1e12 + 1e1,
    base10_sec: "1000.00000001",
    base10_milli: "1000000.00001",
    base10_micro: "1000000000.01",
    base10_nano: "1000000000010",
    iso8601: "PT16M40.00000001S",
}, struct { td: time::Duration, base10_sec: string, base10_milli: string, base10_micro: string, base10_nano: string, iso8601: string } {
    td: 1e12 + 1e0,
    base10_sec: "1000.000000001",
    base10_milli: "1000000.000001",
    base10_micro: "1000000000.001",
    base10_nano: "1000000000001",
    iso8601: "PT16M40.000000001S",
}, struct { td: time::Duration, base10_sec: string, base10_milli: string, base10_micro: string, base10_nano: string, iso8601: string } {
    td: +(1e9 + 1),
    base10_sec: "1.000000001",
    base10_milli: "1000.000001",
    base10_micro: "1000000.001",
    base10_nano: "1000000001",
    iso8601: "PT1.000000001S",
}, struct { td: time::Duration, base10_sec: string, base10_milli: string, base10_micro: string, base10_nano: string, iso8601: string } {
    td: +1e9,
    base10_sec: "1",
    base10_milli: "1000",
    base10_micro: "1000000",
    base10_nano: "1000000000",
    iso8601: "PT1S",
}, struct { td: time::Duration, base10_sec: string, base10_milli: string, base10_micro: string, base10_nano: string, iso8601: string } {
    td: +(1e9 - 1),
    base10_sec: "0.999999999",
    base10_milli: "999.999999",
    base10_micro: "999999.999",
    base10_nano: "999999999",
    iso8601: "PT0.999999999S",
}, struct { td: time::Duration, base10_sec: string, base10_milli: string, base10_micro: string, base10_nano: string, iso8601: string } {
    td: +100000000,
    base10_sec: "0.1",
    base10_milli: "100",
    base10_micro: "100000",
    base10_nano: "100000000",
    iso8601: "PT0.1S",
}, struct { td: time::Duration, base10_sec: string, base10_milli: string, base10_micro: string, base10_nano: string, iso8601: string } {
    td: +120000000,
    base10_sec: "0.12",
    base10_milli: "120",
    base10_micro: "120000",
    base10_nano: "120000000",
    iso8601: "PT0.12S",
}, struct { td: time::Duration, base10_sec: string, base10_milli: string, base10_micro: string, base10_nano: string, iso8601: string } {
    td: +123000000,
    base10_sec: "0.123",
    base10_milli: "123",
    base10_micro: "123000",
    base10_nano: "123000000",
    iso8601: "PT0.123S",
}, struct { td: time::Duration, base10_sec: string, base10_milli: string, base10_micro: string, base10_nano: string, iso8601: string } {
    td: +123400000,
    base10_sec: "0.1234",
    base10_milli: "123.4",
    base10_micro: "123400",
    base10_nano: "123400000",
    iso8601: "PT0.1234S",
}, struct { td: time::Duration, base10_sec: string, base10_milli: string, base10_micro: string, base10_nano: string, iso8601: string } {
    td: +123450000,
    base10_sec: "0.12345",
    base10_milli: "123.45",
    base10_micro: "123450",
    base10_nano: "123450000",
    iso8601: "PT0.12345S",
}, struct { td: time::Duration, base10_sec: string, base10_milli: string, base10_micro: string, base10_nano: string, iso8601: string } {
    td: +123456000,
    base10_sec: "0.123456",
    base10_milli: "123.456",
    base10_micro: "123456",
    base10_nano: "123456000",
    iso8601: "PT0.123456S",
}, struct { td: time::Duration, base10_sec: string, base10_milli: string, base10_micro: string, base10_nano: string, iso8601: string } {
    td: +123456700,
    base10_sec: "0.1234567",
    base10_milli: "123.4567",
    base10_micro: "123456.7",
    base10_nano: "123456700",
    iso8601: "PT0.1234567S",
}, struct { td: time::Duration, base10_sec: string, base10_milli: string, base10_micro: string, base10_nano: string, iso8601: string } {
    td: +123456780,
    base10_sec: "0.12345678",
    base10_milli: "123.45678",
    base10_micro: "123456.78",
    base10_nano: "123456780",
    iso8601: "PT0.12345678S",
}, struct { td: time::Duration, base10_sec: string, base10_milli: string, base10_micro: string, base10_nano: string, iso8601: string } {
    td: +123456789,
    base10_sec: "0.123456789",
    base10_milli: "123.456789",
    base10_micro: "123456.789",
    base10_nano: "123456789",
    iso8601: "PT0.123456789S",
}, struct { td: time::Duration, base10_sec: string, base10_milli: string, base10_micro: string, base10_nano: string, iso8601: string } {
    td: +12345678,
    base10_sec: "0.012345678",
    base10_milli: "12.345678",
    base10_micro: "12345.678",
    base10_nano: "12345678",
    iso8601: "PT0.012345678S",
}, struct { td: time::Duration, base10_sec: string, base10_milli: string, base10_micro: string, base10_nano: string, iso8601: string } {
    td: +1234567,
    base10_sec: "0.001234567",
    base10_milli: "1.234567",
    base10_micro: "1234.567",
    base10_nano: "1234567",
    iso8601: "PT0.001234567S",
}, struct { td: time::Duration, base10_sec: string, base10_milli: string, base10_micro: string, base10_nano: string, iso8601: string } {
    td: +123456,
    base10_sec: "0.000123456",
    base10_milli: "0.123456",
    base10_micro: "123.456",
    base10_nano: "123456",
    iso8601: "PT0.000123456S",
}, struct { td: time::Duration, base10_sec: string, base10_milli: string, base10_micro: string, base10_nano: string, iso8601: string } {
    td: +12345,
    base10_sec: "0.000012345",
    base10_milli: "0.012345",
    base10_micro: "12.345",
    base10_nano: "12345",
    iso8601: "PT0.000012345S",
}, struct { td: time::Duration, base10_sec: string, base10_milli: string, base10_micro: string, base10_nano: string, iso8601: string } {
    td: +1234,
    base10_sec: "0.000001234",
    base10_milli: "0.001234",
    base10_micro: "1.234",
    base10_nano: "1234",
    iso8601: "PT0.000001234S",
}, struct { td: time::Duration, base10_sec: string, base10_milli: string, base10_micro: string, base10_nano: string, iso8601: string } {
    td: +123,
    base10_sec: "0.000000123",
    base10_milli: "0.000123",
    base10_micro: "0.123",
    base10_nano: "123",
    iso8601: "PT0.000000123S",
}, struct { td: time::Duration, base10_sec: string, base10_milli: string, base10_micro: string, base10_nano: string, iso8601: string } {
    td: +12,
    base10_sec: "0.000000012",
    base10_milli: "0.000012",
    base10_micro: "0.012",
    base10_nano: "12",
    iso8601: "PT0.000000012S",
}, struct { td: time::Duration, base10_sec: string, base10_milli: string, base10_micro: string, base10_nano: string, iso8601: string } {
    td: +1,
    base10_sec: "0.000000001",
    base10_milli: "0.000001",
    base10_micro: "0.001",
    base10_nano: "1",
    iso8601: "PT0.000000001S",
}, struct { td: time::Duration, base10_sec: string, base10_milli: string, base10_micro: string, base10_nano: string, iso8601: string } {
    td: 0,
    base10_sec: "0",
    base10_milli: "0",
    base10_micro: "0",
    base10_nano: "0",
    iso8601: "PT0S",
}, struct { td: time::Duration, base10_sec: string, base10_milli: string, base10_micro: string, base10_nano: string, iso8601: string } {
    td: -1,
    base10_sec: "-0.000000001",
    base10_milli: "-0.000001",
    base10_micro: "-0.001",
    base10_nano: "-1",
    iso8601: "-PT0.000000001S",
}, struct { td: time::Duration, base10_sec: string, base10_milli: string, base10_micro: string, base10_nano: string, iso8601: string } {
    td: -12,
    base10_sec: "-0.000000012",
    base10_milli: "-0.000012",
    base10_micro: "-0.012",
    base10_nano: "-12",
    iso8601: "-PT0.000000012S",
}, struct { td: time::Duration, base10_sec: string, base10_milli: string, base10_micro: string, base10_nano: string, iso8601: string } {
    td: -123,
    base10_sec: "-0.000000123",
    base10_milli: "-0.000123",
    base10_micro: "-0.123",
    base10_nano: "-123",
    iso8601: "-PT0.000000123S",
}, struct { td: time::Duration, base10_sec: string, base10_milli: string, base10_micro: string, base10_nano: string, iso8601: string } {
    td: -1234,
    base10_sec: "-0.000001234",
    base10_milli: "-0.001234",
    base10_micro: "-1.234",
    base10_nano: "-1234",
    iso8601: "-PT0.000001234S",
}, struct { td: time::Duration, base10_sec: string, base10_milli: string, base10_micro: string, base10_nano: string, iso8601: string } {
    td: -12345,
    base10_sec: "-0.000012345",
    base10_milli: "-0.012345",
    base10_micro: "-12.345",
    base10_nano: "-12345",
    iso8601: "-PT0.000012345S",
}, struct { td: time::Duration, base10_sec: string, base10_milli: string, base10_micro: string, base10_nano: string, iso8601: string } {
    td: -123456,
    base10_sec: "-0.000123456",
    base10_milli: "-0.123456",
    base10_micro: "-123.456",
    base10_nano: "-123456",
    iso8601: "-PT0.000123456S",
}, struct { td: time::Duration, base10_sec: string, base10_milli: string, base10_micro: string, base10_nano: string, iso8601: string } {
    td: -1234567,
    base10_sec: "-0.001234567",
    base10_milli: "-1.234567",
    base10_micro: "-1234.567",
    base10_nano: "-1234567",
    iso8601: "-PT0.001234567S",
}, struct { td: time::Duration, base10_sec: string, base10_milli: string, base10_micro: string, base10_nano: string, iso8601: string } {
    td: -12345678,
    base10_sec: "-0.012345678",
    base10_milli: "-12.345678",
    base10_micro: "-12345.678",
    base10_nano: "-12345678",
    iso8601: "-PT0.012345678S",
}, struct { td: time::Duration, base10_sec: string, base10_milli: string, base10_micro: string, base10_nano: string, iso8601: string } {
    td: -123456789,
    base10_sec: "-0.123456789",
    base10_milli: "-123.456789",
    base10_micro: "-123456.789",
    base10_nano: "-123456789",
    iso8601: "-PT0.123456789S",
}, struct { td: time::Duration, base10_sec: string, base10_milli: string, base10_micro: string, base10_nano: string, iso8601: string } {
    td: -123456780,
    base10_sec: "-0.12345678",
    base10_milli: "-123.45678",
    base10_micro: "-123456.78",
    base10_nano: "-123456780",
    iso8601: "-PT0.12345678S",
}, struct { td: time::Duration, base10_sec: string, base10_milli: string, base10_micro: string, base10_nano: string, iso8601: string } {
    td: -123456700,
    base10_sec: "-0.1234567",
    base10_milli: "-123.4567",
    base10_micro: "-123456.7",
    base10_nano: "-123456700",
    iso8601: "-PT0.1234567S",
}, struct { td: time::Duration, base10_sec: string, base10_milli: string, base10_micro: string, base10_nano: string, iso8601: string } {
    td: -123456000,
    base10_sec: "-0.123456",
    base10_milli: "-123.456",
    base10_micro: "-123456",
    base10_nano: "-123456000",
    iso8601: "-PT0.123456S",
}, struct { td: time::Duration, base10_sec: string, base10_milli: string, base10_micro: string, base10_nano: string, iso8601: string } {
    td: -123450000,
    base10_sec: "-0.12345",
    base10_milli: "-123.45",
    base10_micro: "-123450",
    base10_nano: "-123450000",
    iso8601: "-PT0.12345S",
}, struct { td: time::Duration, base10_sec: string, base10_milli: string, base10_micro: string, base10_nano: string, iso8601: string } {
    td: -123400000,
    base10_sec: "-0.1234",
    base10_milli: "-123.4",
    base10_micro: "-123400",
    base10_nano: "-123400000",
    iso8601: "-PT0.1234S",
}, struct { td: time::Duration, base10_sec: string, base10_milli: string, base10_micro: string, base10_nano: string, iso8601: string } {
    td: -123000000,
    base10_sec: "-0.123",
    base10_milli: "-123",
    base10_micro: "-123000",
    base10_nano: "-123000000",
    iso8601: "-PT0.123S",
}, struct { td: time::Duration, base10_sec: string, base10_milli: string, base10_micro: string, base10_nano: string, iso8601: string } {
    td: -120000000,
    base10_sec: "-0.12",
    base10_milli: "-120",
    base10_micro: "-120000",
    base10_nano: "-120000000",
    iso8601: "-PT0.12S",
}, struct { td: time::Duration, base10_sec: string, base10_milli: string, base10_micro: string, base10_nano: string, iso8601: string } {
    td: -100000000,
    base10_sec: "-0.1",
    base10_milli: "-100",
    base10_micro: "-100000",
    base10_nano: "-100000000",
    iso8601: "-PT0.1S",
}, struct { td: time::Duration, base10_sec: string, base10_milli: string, base10_micro: string, base10_nano: string, iso8601: string } {
    td: -(1e9 - 1),
    base10_sec: "-0.999999999",
    base10_milli: "-999.999999",
    base10_micro: "-999999.999",
    base10_nano: "-999999999",
    iso8601: "-PT0.999999999S",
}, struct { td: time::Duration, base10_sec: string, base10_milli: string, base10_micro: string, base10_nano: string, iso8601: string } {
    td: -1e9,
    base10_sec: "-1",
    base10_milli: "-1000",
    base10_micro: "-1000000",
    base10_nano: "-1000000000",
    iso8601: "-PT1S",
}, struct { td: time::Duration, base10_sec: string, base10_milli: string, base10_micro: string, base10_nano: string, iso8601: string } {
    td: -(1e9 + 1),
    base10_sec: "-1.000000001",
    base10_milli: "-1000.000001",
    base10_micro: "-1000000.001",
    base10_nano: "-1000000001",
    iso8601: "-PT1.000000001S",
}, struct { td: time::Duration, base10_sec: string, base10_milli: string, base10_micro: string, base10_nano: string, iso8601: string } {
    td: math::MIN_INT64,
    base10_sec: "-9223372036.854775808",
    base10_milli: "-9223372036854.775808",
    base10_micro: "-9223372036854775.808",
    base10_nano: "-9223372036854775808",
    iso8601: "-PT2562047H47M16.854775808S",
}]

export function test_format_duration(mutable t: &testing::T) {
    let mutable got_buf: [byte] = nil
    let check = function(td: time::Duration, s: string, base: uint64) {
        let mutable a = DurationArshaler { td: td, base: base }
        (got_buf, _) = a.append_marshal(got_buf[..<0])
        if got_buf as string != s {
            t.common.errorf("formatDuration(%d, %s) = %q, want %q", td, base_label(base), got_buf as string, s)
        }
        {
            let err = a.unmarshal(got_buf)
            if err != nil {
                t.common.errorf("parseDuration(%q, %s) error: %v", got_buf, base_label(base), err)
            }
        }
        if a.td != td {
            t.common.errorf("parseDuration(%q, %s) = %d, want %d", got_buf, base_label(base), a.td, td)
        }
    }
    for tt in format_duration_testdata {
        check(tt.td, tt.base10_sec, 1e9)
        check(tt.td, tt.base10_milli, 1e6)
        check(tt.td, tt.base10_micro, 1e3)
        check(tt.td, tt.base10_nano, 1e0)
        check(tt.td, tt.iso8601, 8601)
    }
}

let parse_duration_testdata: [struct { in: string, base: uint64, want: time::Duration, want_err: Error }] = [struct { in: string, base: uint64, want: time::Duration, want_err: Error } {
    in: "0",
    base: 1e0,
    want: 0,
    want_err: nil,
}, struct { in: string, base: uint64, want: time::Duration, want_err: Error } {
    in: "0.",
    base: 1e0,
    want: 0,
    want_err: strconv::err_syntax,
}, struct { in: string, base: uint64, want: time::Duration, want_err: Error } {
    in: "0.0",
    base: 1e0,
    want: 0,
    want_err: nil,
}, struct { in: string, base: uint64, want: time::Duration, want_err: Error } {
    in: "0.00",
    base: 1e0,
    want: 0,
    want_err: nil,
}, struct { in: string, base: uint64, want: time::Duration, want_err: Error } {
    in: "00.0",
    base: 1e0,
    want: 0,
    want_err: strconv::err_syntax,
}, struct { in: string, base: uint64, want: time::Duration, want_err: Error } {
    in: "+0",
    base: 1e0,
    want: 0,
    want_err: strconv::err_syntax,
}, struct { in: string, base: uint64, want: time::Duration, want_err: Error } {
    in: "1e0",
    base: 1e0,
    want: 0,
    want_err: strconv::err_syntax,
}, struct { in: string, base: uint64, want: time::Duration, want_err: Error } {
    in: "1.000000000x",
    base: 1e9,
    want: 0,
    want_err: strconv::err_syntax,
}, struct { in: string, base: uint64, want: time::Duration, want_err: Error } {
    in: "1.000000x",
    base: 1e6,
    want: 0,
    want_err: strconv::err_syntax,
}, struct { in: string, base: uint64, want: time::Duration, want_err: Error } {
    in: "1.000x",
    base: 1e3,
    want: 0,
    want_err: strconv::err_syntax,
}, struct { in: string, base: uint64, want: time::Duration, want_err: Error } {
    in: "1.x",
    base: 1e0,
    want: 0,
    want_err: strconv::err_syntax,
}, struct { in: string, base: uint64, want: time::Duration, want_err: Error } {
    in: "1.0000000009",
    base: 1e9,
    want: +time::SECOND,
    want_err: nil,
}, struct { in: string, base: uint64, want: time::Duration, want_err: Error } {
    in: "1.0000009",
    base: 1e6,
    want: +time::MILLISECOND,
    want_err: nil,
}, struct { in: string, base: uint64, want: time::Duration, want_err: Error } {
    in: "1.0009",
    base: 1e3,
    want: +time::MICROSECOND,
    want_err: nil,
}, struct { in: string, base: uint64, want: time::Duration, want_err: Error } {
    in: "1.9",
    base: 1e0,
    want: +time::NANOSECOND,
    want_err: nil,
}, struct { in: string, base: uint64, want: time::Duration, want_err: Error } {
    in: "-9223372036854775809",
    base: 1e0,
    want: 0,
    want_err: strconv::err_range,
}, struct { in: string, base: uint64, want: time::Duration, want_err: Error } {
    in: "9223372036854775.808",
    base: 1e3,
    want: 0,
    want_err: strconv::err_range,
}, struct { in: string, base: uint64, want: time::Duration, want_err: Error } {
    in: "-9223372036854.775809",
    base: 1e6,
    want: 0,
    want_err: strconv::err_range,
}, struct { in: string, base: uint64, want: time::Duration, want_err: Error } {
    in: "9223372036.854775808",
    base: 1e9,
    want: 0,
    want_err: strconv::err_range,
}, struct { in: string, base: uint64, want: time::Duration, want_err: Error } {
    in: "-1.9",
    base: 1e0,
    want: -time::NANOSECOND,
    want_err: nil,
}, struct { in: string, base: uint64, want: time::Duration, want_err: Error } {
    in: "-1.0009",
    base: 1e3,
    want: -time::MICROSECOND,
    want_err: nil,
}, struct { in: string, base: uint64, want: time::Duration, want_err: Error } {
    in: "-1.0000009",
    base: 1e6,
    want: -time::MILLISECOND,
    want_err: nil,
}, struct { in: string, base: uint64, want: time::Duration, want_err: Error } {
    in: "-1.0000000009",
    base: 1e9,
    want: -time::SECOND,
    want_err: nil,
}, struct { in: string, base: uint64, want: time::Duration, want_err: Error } {
    in: "",
    base: 8601,
    want: 0,
    want_err: strconv::err_syntax,
}, struct { in: string, base: uint64, want: time::Duration, want_err: Error } {
    in: "P",
    base: 8601,
    want: 0,
    want_err: strconv::err_syntax,
}, struct { in: string, base: uint64, want: time::Duration, want_err: Error } {
    in: "PT",
    base: 8601,
    want: 0,
    want_err: strconv::err_syntax,
}, struct { in: string, base: uint64, want: time::Duration, want_err: Error } {
    in: "PT0",
    base: 8601,
    want: 0,
    want_err: strconv::err_syntax,
}, struct { in: string, base: uint64, want: time::Duration, want_err: Error } {
    in: "DT0S",
    base: 8601,
    want: 0,
    want_err: strconv::err_syntax,
}, struct { in: string, base: uint64, want: time::Duration, want_err: Error } {
    in: "PT0S",
    base: 8601,
    want: 0,
    want_err: nil,
}, struct { in: string, base: uint64, want: time::Duration, want_err: Error } {
    in: " PT0S",
    base: 8601,
    want: 0,
    want_err: strconv::err_syntax,
}, struct { in: string, base: uint64, want: time::Duration, want_err: Error } {
    in: "PT0S ",
    base: 8601,
    want: 0,
    want_err: strconv::err_syntax,
}, struct { in: string, base: uint64, want: time::Duration, want_err: Error } {
    in: "+PT0S",
    base: 8601,
    want: 0,
    want_err: nil,
}, struct { in: string, base: uint64, want: time::Duration, want_err: Error } {
    in: "PT0.M",
    base: 8601,
    want: 0,
    want_err: strconv::err_syntax,
}, struct { in: string, base: uint64, want: time::Duration, want_err: Error } {
    in: "PT0.S",
    base: 8601,
    want: 0,
    want_err: strconv::err_syntax,
}, struct { in: string, base: uint64, want: time::Duration, want_err: Error } {
    in: "PT0.0S",
    base: 8601,
    want: 0,
    want_err: nil,
}, struct { in: string, base: uint64, want: time::Duration, want_err: Error } {
    in: "PT0.0_0H",
    base: 8601,
    want: 0,
    want_err: strconv::err_syntax,
}, struct { in: string, base: uint64, want: time::Duration, want_err: Error } {
    in: "PT0.0_0M",
    base: 8601,
    want: 0,
    want_err: strconv::err_syntax,
}, struct { in: string, base: uint64, want: time::Duration, want_err: Error } {
    in: "PT0.0_0S",
    base: 8601,
    want: 0,
    want_err: strconv::err_syntax,
}, struct { in: string, base: uint64, want: time::Duration, want_err: Error } {
    in: "PT.0S",
    base: 8601,
    want: 0,
    want_err: strconv::err_syntax,
}, struct { in: string, base: uint64, want: time::Duration, want_err: Error } {
    in: "PT00.0S",
    base: 8601,
    want: 0,
    want_err: nil,
}, struct { in: string, base: uint64, want: time::Duration, want_err: Error } {
    in: "PT0S",
    base: 8601,
    want: 0,
    want_err: nil,
}, struct { in: string, base: uint64, want: time::Duration, want_err: Error } {
    in: "PT1,5S",
    base: 8601,
    want: time::SECOND + 500 * time::MILLISECOND,
    want_err: nil,
}, struct { in: string, base: uint64, want: time::Duration, want_err: Error } {
    in: "PT1H",
    base: 8601,
    want: time::HOUR,
    want_err: nil,
}, struct { in: string, base: uint64, want: time::Duration, want_err: Error } {
    in: "PT1H0S",
    base: 8601,
    want: time::HOUR,
    want_err: nil,
}, struct { in: string, base: uint64, want: time::Duration, want_err: Error } {
    in: "PT0S",
    base: 8601,
    want: 0,
    want_err: nil,
}, struct { in: string, base: uint64, want: time::Duration, want_err: Error } {
    in: "PT00S",
    base: 8601,
    want: 0,
    want_err: nil,
}, struct { in: string, base: uint64, want: time::Duration, want_err: Error } {
    in: "PT000S",
    base: 8601,
    want: 0,
    want_err: nil,
}, struct { in: string, base: uint64, want: time::Duration, want_err: Error } {
    in: "PTS",
    base: 8601,
    want: 0,
    want_err: strconv::err_syntax,
}, struct { in: string, base: uint64, want: time::Duration, want_err: Error } {
    in: "PT1M",
    base: 8601,
    want: time::MINUTE,
    want_err: nil,
}, struct { in: string, base: uint64, want: time::Duration, want_err: Error } {
    in: "PT01M",
    base: 8601,
    want: time::MINUTE,
    want_err: nil,
}, struct { in: string, base: uint64, want: time::Duration, want_err: Error } {
    in: "PT001M",
    base: 8601,
    want: time::MINUTE,
    want_err: nil,
}, struct { in: string, base: uint64, want: time::Duration, want_err: Error } {
    in: "PT1H59S",
    base: 8601,
    want: time::HOUR + 59 * time::SECOND,
    want_err: nil,
}, struct { in: string, base: uint64, want: time::Duration, want_err: Error } {
    in: "PT123H4M56.789S",
    base: 8601,
    want: 123 * time::HOUR + 4 * time::MINUTE + 56 * time::SECOND + 789 * time::MILLISECOND,
    want_err: nil,
}, struct { in: string, base: uint64, want: time::Duration, want_err: Error } {
    in: "-PT123H4M56.789S",
    base: 8601,
    want: -123 * time::HOUR - 4 * time::MINUTE - 56 * time::SECOND - 789 * time::MILLISECOND,
    want_err: nil,
}, struct { in: string, base: uint64, want: time::Duration, want_err: Error } {
    in: "PT0H0S",
    base: 8601,
    want: 0,
    want_err: nil,
}, struct { in: string, base: uint64, want: time::Duration, want_err: Error } {
    in: "PT0H",
    base: 8601,
    want: 0,
    want_err: nil,
}, struct { in: string, base: uint64, want: time::Duration, want_err: Error } {
    in: "PT0M",
    base: 8601,
    want: 0,
    want_err: nil,
}, struct { in: string, base: uint64, want: time::Duration, want_err: Error } {
    in: "-PT0S",
    base: 8601,
    want: 0,
    want_err: nil,
}, struct { in: string, base: uint64, want: time::Duration, want_err: Error } {
    in: "PT1M0S",
    base: 8601,
    want: time::MINUTE,
    want_err: nil,
}, struct { in: string, base: uint64, want: time::Duration, want_err: Error } {
    in: "PT0H1M0S",
    base: 8601,
    want: time::MINUTE,
    want_err: nil,
}, struct { in: string, base: uint64, want: time::Duration, want_err: Error } {
    in: "PT01H02M03S",
    base: 8601,
    want: 1 * time::HOUR + 2 * time::MINUTE + 3 * time::SECOND,
    want_err: nil,
}, struct { in: string, base: uint64, want: time::Duration, want_err: Error } {
    in: "PT0,123S",
    base: 8601,
    want: 123 * time::MILLISECOND,
    want_err: nil,
}, struct { in: string, base: uint64, want: time::Duration, want_err: Error } {
    in: "PT1.S",
    base: 8601,
    want: 0,
    want_err: strconv::err_syntax,
}, struct { in: string, base: uint64, want: time::Duration, want_err: Error } {
    in: "PT1.000S",
    base: 8601,
    want: time::SECOND,
    want_err: nil,
}, struct { in: string, base: uint64, want: time::Duration, want_err: Error } {
    in: "PT0.025H",
    base: 8601,
    want: time::MINUTE + 30 * time::SECOND,
    want_err: nil,
}, struct { in: string, base: uint64, want: time::Duration, want_err: Error } {
    in: "PT0.025H0M",
    base: 8601,
    want: 0,
    want_err: strconv::err_syntax,
}, struct { in: string, base: uint64, want: time::Duration, want_err: Error } {
    in: "PT1.5M",
    base: 8601,
    want: time::MINUTE + 30 * time::SECOND,
    want_err: nil,
}, struct { in: string, base: uint64, want: time::Duration, want_err: Error } {
    in: "PT1.5M0S",
    base: 8601,
    want: 0,
    want_err: strconv::err_syntax,
}, struct { in: string, base: uint64, want: time::Duration, want_err: Error } {
    in: "PT60M",
    base: 8601,
    want: time::HOUR,
    want_err: nil,
}, struct { in: string, base: uint64, want: time::Duration, want_err: Error } {
    in: "PT3600S",
    base: 8601,
    want: time::HOUR,
    want_err: nil,
}, struct { in: string, base: uint64, want: time::Duration, want_err: Error } {
    in: "PT1H2M3.0S",
    base: 8601,
    want: 1 * time::HOUR + 2 * time::MINUTE + 3 * time::SECOND,
    want_err: nil,
}, struct { in: string, base: uint64, want: time::Duration, want_err: Error } {
    in: "pt1h2m3,0s",
    base: 8601,
    want: 1 * time::HOUR + 2 * time::MINUTE + 3 * time::SECOND,
    want_err: nil,
}, struct { in: string, base: uint64, want: time::Duration, want_err: Error } {
    in: "PT-1H-2M-3S",
    base: 8601,
    want: 0,
    want_err: strconv::err_syntax,
}, struct { in: string, base: uint64, want: time::Duration, want_err: Error } {
    in: "P1Y",
    base: 8601,
    want: (DAYS_PER_YEAR * 24 * 60 * 60 * 1e9) as time::Duration,
    want_err: err_inaccurate_date_units,
}, struct { in: string, base: uint64, want: time::Duration, want_err: Error } {
    in: "P1.0Y",
    base: 8601,
    want: 0,
    want_err: strconv::err_syntax,
}, struct { in: string, base: uint64, want: time::Duration, want_err: Error } {
    in: "P1M",
    base: 8601,
    want: (DAYS_PER_YEAR / 12 * 24 * 60 * 60 * 1e9) as time::Duration,
    want_err: err_inaccurate_date_units,
}, struct { in: string, base: uint64, want: time::Duration, want_err: Error } {
    in: "P1.0M",
    base: 8601,
    want: 0,
    want_err: strconv::err_syntax,
}, struct { in: string, base: uint64, want: time::Duration, want_err: Error } {
    in: "P1W",
    base: 8601,
    want: 7 * 24 * time::HOUR,
    want_err: err_inaccurate_date_units,
}, struct { in: string, base: uint64, want: time::Duration, want_err: Error } {
    in: "P1.0W",
    base: 8601,
    want: 0,
    want_err: strconv::err_syntax,
}, struct { in: string, base: uint64, want: time::Duration, want_err: Error } {
    in: "P1D",
    base: 8601,
    want: 24 * time::HOUR,
    want_err: err_inaccurate_date_units,
}, struct { in: string, base: uint64, want: time::Duration, want_err: Error } {
    in: "P1.0D",
    base: 8601,
    want: 0,
    want_err: strconv::err_syntax,
}, struct { in: string, base: uint64, want: time::Duration, want_err: Error } {
    in: "P1W1S",
    base: 8601,
    want: 0,
    want_err: strconv::err_syntax,
}, struct { in: string, base: uint64, want: time::Duration, want_err: Error } {
    in: "-P1Y2M3W4DT5H6M7.8S",
    base: 8601,
    want: -(((14 * DAYS_PER_YEAR / 12 * 24 * 60 * 60 * 1e9) as time::Duration) + (((3 * 7 + 4) * 24 * 60 * 60 * 1e9) as time::Duration) + 5 * time::HOUR + 6 * time::MINUTE + 7 * time::SECOND + 800 * time::MILLISECOND),
    want_err: err_inaccurate_date_units,
}, struct { in: string, base: uint64, want: time::Duration, want_err: Error } {
    in: "-p1y2m3w4dt5h6m7.8s",
    base: 8601,
    want: -(((14 * DAYS_PER_YEAR / 12 * 24 * 60 * 60 * 1e9) as time::Duration) + (((3 * 7 + 4) * 24 * 60 * 60 * 1e9) as time::Duration) + 5 * time::HOUR + 6 * time::MINUTE + 7 * time::SECOND + 800 * time::MILLISECOND),
    want_err: err_inaccurate_date_units,
}, struct { in: string, base: uint64, want: time::Duration, want_err: Error } {
    in: "P0Y0M0DT1H2M3S",
    base: 8601,
    want: 1 * time::HOUR + 2 * time::MINUTE + 3 * time::SECOND,
    want_err: err_inaccurate_date_units,
}, struct { in: string, base: uint64, want: time::Duration, want_err: Error } {
    in: "PT0.0000000001S",
    base: 8601,
    want: 0,
    want_err: nil,
}, struct { in: string, base: uint64, want: time::Duration, want_err: Error } {
    in: "PT0.0000000005S",
    base: 8601,
    want: 0,
    want_err: nil,
}, struct { in: string, base: uint64, want: time::Duration, want_err: Error } {
    in: "PT0.000000000500000000S",
    base: 8601,
    want: 0,
    want_err: nil,
}, struct { in: string, base: uint64, want: time::Duration, want_err: Error } {
    in: "PT0.000000000499999999S",
    base: 8601,
    want: 0,
    want_err: nil,
}, struct { in: string, base: uint64, want: time::Duration, want_err: Error } {
    in: "PT2562047H47M16.854775808S",
    base: 8601,
    want: 0,
    want_err: strconv::err_range,
}, struct { in: string, base: uint64, want: time::Duration, want_err: Error } {
    in: "-PT2562047H47M16.854775809S",
    base: 8601,
    want: 0,
    want_err: strconv::err_range,
}, struct { in: string, base: uint64, want: time::Duration, want_err: Error } {
    in: "PT9223372036.854775807S",
    base: 8601,
    want: math::MAX_INT64,
    want_err: nil,
}, struct { in: string, base: uint64, want: time::Duration, want_err: Error } {
    in: "PT9223372036.854775808S",
    base: 8601,
    want: 0,
    want_err: strconv::err_range,
}, struct { in: string, base: uint64, want: time::Duration, want_err: Error } {
    in: "-PT9223372036.854775808S",
    base: 8601,
    want: math::MIN_INT64,
    want_err: nil,
}, struct { in: string, base: uint64, want: time::Duration, want_err: Error } {
    in: "-PT9223372036.854775809S",
    base: 8601,
    want: 0,
    want_err: strconv::err_range,
}, struct { in: string, base: uint64, want: time::Duration, want_err: Error } {
    in: "PT18446744073709551616S",
    base: 8601,
    want: 0,
    want_err: strconv::err_range,
}, struct { in: string, base: uint64, want: time::Duration, want_err: Error } {
    in: "PT5124096H",
    base: 8601,
    want: 0,
    want_err: strconv::err_range,
}, struct { in: string, base: uint64, want: time::Duration, want_err: Error } {
    in: "PT2562047.7880152155019444H",
    base: 8601,
    want: math::MAX_INT64,
    want_err: nil,
}, struct { in: string, base: uint64, want: time::Duration, want_err: Error } {
    in: "PT2562047.7880152155022222H",
    base: 8601,
    want: 0,
    want_err: strconv::err_range,
}, struct { in: string, base: uint64, want: time::Duration, want_err: Error } {
    in: "PT5124094H94M33.709551616S",
    base: 8601,
    want: 0,
    want_err: strconv::err_range,
}]

export function test_parse_duration(mutable t: &testing::T) {
    for tt in parse_duration_testdata {
        let mutable a = DurationArshaler { base: tt.base }
        {
            let err = a.unmarshal(tt.in as [byte])
            when {
                a.td != tt.want => {
                    t.common.errorf("parseDuration(%q, %s) = %v, want %v", tt.in, base_label(tt.base), a.td, tt.want)
                }
                not errors::is(err, tt.want_err) => {
                    t.common.errorf("parseDuration(%q, %s) error = %v, want %v", tt.in, base_label(tt.base), err, tt.want_err)
                }
            }
        }
    }
}

export function fuzz_format_duration(mutable f: &testing::F) {
    for tt in format_duration_testdata {
        f.add(tt.td as int64)
    }
    f.fuzz(function(mutable t: &testing::T, want: int64) {
        let mutable buf: [byte] = nil
        for base in [1e0, 1e3, 1e6, 1e9, 8601] {
            let mutable a = DurationArshaler { td: want as time::Duration, base: base }
            (buf, _) = a.append_marshal(buf[..<0])
            {
                let err = a.unmarshal(buf)
                when {
                    err != nil => {
                        t.common.fatalf("parseDuration(%q, %s) error: %v", buf, base_label(base), err)
                    }
                    a.td != want as time::Duration => {
                        t.common.fatalf("parseDuration(%q, %s) = %v, want %v", buf, base_label(base), a.td, want as time::Duration)
                    }
                }
            }
        }
    })
}

export function fuzz_parse_duration(mutable f: &testing::F) {
    for tt in parse_duration_testdata {
        f.add(tt.in as [byte])
    }
    f.fuzz(function(mutable t: &testing::T, in: [byte]) {
        for base in [1e0, 1e3, 1e6, 1e9, 8601] {
            let mutable a = DurationArshaler { base: base }
            {
                let err = a.unmarshal(in)
                when {
                    err != nil => {
                    }
                    base != 8601 => {
                        {
                            let (n, err) = jsonwire::consume_number(in)
                            if err != nil or n != in.length() {
                                t.common.fatalf("parseDuration(%q) error is nil for invalid JSON number", in)
                            }
                        }
                    }
                }
            }
        }
    })
}

struct FormatTimeTestdataEntry {
    ts: time::Time,
    unix_sec: string,
    unix_milli: string,
    unix_micro: string,
    unix_nano: string,
}

let format_time_testdata = function() -> [FormatTimeTestdataEntry] {
    let mutable out: [FormatTimeTestdataEntry] = [FormatTimeTestdataEntry {
        ts: time::unix(math::MAX_INT64 / (1e0 as int64), 1e9 - 1).utc(),
        unix_sec: "9223372036854775807.999999999",
        unix_milli: "9223372036854775807999.999999",
        unix_micro: "9223372036854775807999999.999",
        unix_nano: "9223372036854775807999999999",
    }, FormatTimeTestdataEntry {
        ts: time::unix(math::MAX_INT64 / (1e1 as int64), 1e9 - 1).utc(),
        unix_sec: "922337203685477580.999999999",
        unix_milli: "922337203685477580999.999999",
        unix_micro: "922337203685477580999999.999",
        unix_nano: "922337203685477580999999999",
    }, FormatTimeTestdataEntry {
        ts: time::unix(math::MAX_INT64 / (1e2 as int64), 1e9 - 1).utc(),
        unix_sec: "92233720368547758.999999999",
        unix_milli: "92233720368547758999.999999",
        unix_micro: "92233720368547758999999.999",
        unix_nano: "92233720368547758999999999",
    }, FormatTimeTestdataEntry {
        ts: time::unix(math::MIN_INT64, 1).utc(),
        unix_sec: "-9223372036854775807.999999999",
        unix_milli: "-9223372036854775807999.999999",
        unix_micro: "-9223372036854775807999999.999",
        unix_nano: "-9223372036854775807999999999",
    }, FormatTimeTestdataEntry {
        ts: time::unix(math::MIN_INT64, 0).utc(),
        unix_sec: "-9223372036854775808",
        unix_milli: "-9223372036854775808000",
        unix_micro: "-9223372036854775808000000",
        unix_nano: "-9223372036854775808000000000",
    }]
    for tt in format_duration_testdata {
        out = out.appending(FormatTimeTestdataEntry {
            ts: time::unix(0, tt.td as int64).utc(),
            unix_sec: tt.base10_sec,
            unix_milli: tt.base10_milli,
            unix_micro: tt.base10_micro,
            unix_nano: tt.base10_nano,
        })
    }
    return out
}()

export function test_format_time(mutable t: &testing::T) {
    let mutable got_buf: [byte] = nil
    let check = function(ts: time::Time, s: string, pow10: uint64) {
        got_buf = append_time_unix(got_buf[..<0], ts, pow10)
        if got_buf as string != s {
            t.common.errorf("formatTime(time.Unix(%d, %d), %s) = %q, want %q", ts.unix(), ts.nanosecond(), base_label(pow10), got_buf as string, s)
        }
        let (got_ts, err) = parse_time_unix(got_buf, pow10)
        if err != nil {
            t.common.errorf("parseTime(%q, %s) error: %v", got_buf, base_label(pow10), err)
        }
        if not got_ts.equal(ts) {
            t.common.errorf("parseTime(%q, %s) = time.Unix(%d, %d), want time.Unix(%d, %d)", got_buf, base_label(pow10), got_ts.unix(), got_ts.nanosecond(), ts.unix(), ts.nanosecond())
        }
    }
    for tt in format_time_testdata {
        check(tt.ts, tt.unix_sec, 1e0)
        check(tt.ts, tt.unix_milli, 1e3)
        check(tt.ts, tt.unix_micro, 1e6)
        check(tt.ts, tt.unix_nano, 1e9)
    }
}

let parse_time_testdata: [struct { in: string, base: uint64, want: time::Time, want_err: Error }] = [struct { in: string, base: uint64, want: time::Time, want_err: Error } {
    in: "0",
    base: 1e0,
    want: time::unix(0, 0).utc(),
    want_err: nil,
}, struct { in: string, base: uint64, want: time::Time, want_err: Error } {
    in: "0.",
    base: 1e0,
    want: time::Time {},
    want_err: strconv::err_syntax,
}, struct { in: string, base: uint64, want: time::Time, want_err: Error } {
    in: "0.0",
    base: 1e0,
    want: time::unix(0, 0).utc(),
    want_err: nil,
}, struct { in: string, base: uint64, want: time::Time, want_err: Error } {
    in: "0.00",
    base: 1e0,
    want: time::unix(0, 0).utc(),
    want_err: nil,
}, struct { in: string, base: uint64, want: time::Time, want_err: Error } {
    in: "00.0",
    base: 1e0,
    want: time::Time {},
    want_err: strconv::err_syntax,
}, struct { in: string, base: uint64, want: time::Time, want_err: Error } {
    in: "+0",
    base: 1e0,
    want: time::Time {},
    want_err: strconv::err_syntax,
}, struct { in: string, base: uint64, want: time::Time, want_err: Error } {
    in: "1e0",
    base: 1e0,
    want: time::Time {},
    want_err: strconv::err_syntax,
}, struct { in: string, base: uint64, want: time::Time, want_err: Error } {
    in: "1234567890123456789012345678901234567890",
    base: 1e0,
    want: time::Time {},
    want_err: strconv::err_range,
}, struct { in: string, base: uint64, want: time::Time, want_err: Error } {
    in: "9223372036854775808000.000000",
    base: 1e3,
    want: time::Time {},
    want_err: strconv::err_range,
}, struct { in: string, base: uint64, want: time::Time, want_err: Error } {
    in: "9223372036854775807999999.9999",
    base: 1e6,
    want: time::unix(math::MAX_INT64, 1e9 - 1).utc(),
    want_err: nil,
}, struct { in: string, base: uint64, want: time::Time, want_err: Error } {
    in: "9223372036854775807999999999.9",
    base: 1e9,
    want: time::unix(math::MAX_INT64, 1e9 - 1).utc(),
    want_err: nil,
}, struct { in: string, base: uint64, want: time::Time, want_err: Error } {
    in: "9223372036854775807.999999999x",
    base: 1e0,
    want: time::Time {},
    want_err: strconv::err_syntax,
}, struct { in: string, base: uint64, want: time::Time, want_err: Error } {
    in: "9223372036854775807000000000",
    base: 1e9,
    want: time::unix(math::MAX_INT64, 0).utc(),
    want_err: nil,
}, struct { in: string, base: uint64, want: time::Time, want_err: Error } {
    in: "-9223372036854775808",
    base: 1e0,
    want: time::unix(math::MIN_INT64, 0).utc(),
    want_err: nil,
}, struct { in: string, base: uint64, want: time::Time, want_err: Error } {
    in: "-9223372036854775808000.000001",
    base: 1e3,
    want: time::Time {},
    want_err: strconv::err_range,
}, struct { in: string, base: uint64, want: time::Time, want_err: Error } {
    in: "-9223372036854775808000000.0001",
    base: 1e6,
    want: time::unix(math::MIN_INT64, 0).utc(),
    want_err: nil,
}, struct { in: string, base: uint64, want: time::Time, want_err: Error } {
    in: "-9223372036854775808000000000.x",
    base: 1e9,
    want: time::Time {},
    want_err: strconv::err_syntax,
}, struct { in: string, base: uint64, want: time::Time, want_err: Error } {
    in: "-1234567890123456789012345678901234567890",
    base: 1e9,
    want: time::Time {},
    want_err: strconv::err_range,
}]

export function test_parse_time(mutable t: &testing::T) {
    for tt in parse_time_testdata {
        let mutable a = TimeArshaler { base: tt.base }
        {
            let err = a.unmarshal(tt.in as [byte])
            when {
                a.tt != tt.want => {
                    t.common.errorf("parseTime(%q, %s) = time.Unix(%d, %d), want time.Unix(%d, %d)", tt.in, base_label(tt.base), a.tt.unix(), a.tt.nanosecond(), tt.want.unix(), tt.want.nanosecond())
                }
                not errors::is(err, tt.want_err) => {
                    t.common.errorf("parseTime(%q, %s) error = %v, want %v", tt.in, base_label(tt.base), err, tt.want_err)
                }
            }
        }
    }
}

export function fuzz_format_time(mutable f: &testing::F) {
    for tt in format_time_testdata {
        f.add(tt.ts.unix(), tt.ts.nanosecond() as int64)
    }
    f.fuzz(function(mutable t: &testing::T, want_sec: int64, want_nano: int64) {
        let want = time::unix(want_sec, ((want_nano as uint64) % 1e9) as int64).utc()
        let mutable buf: [byte] = nil
        for base in [1e0, 1e3, 1e6, 1e9] {
            let mutable a = TimeArshaler { tt: want, base: base }
            (buf, _) = a.append_marshal(buf[..<0])
            {
                let err = a.unmarshal(buf)
                when {
                    err != nil => {
                        t.common.fatalf("parseTime(%q, %s) error: %v", buf, base_label(base), err)
                    }
                    a.tt != want => {
                        t.common.fatalf("parseTime(%q, %s) = time.Unix(%d, %d), want time.Unix(%d, %d)", buf, base_label(base), a.tt.unix(), a.tt.nanosecond(), want.unix(), want.nanosecond())
                    }
                }
            }
        }
    })
}

export function fuzz_parse_time(mutable f: &testing::F) {
    for tt in parse_time_testdata {
        f.add(tt.in as [byte])
    }
    f.fuzz(function(mutable t: &testing::T, in: [byte]) {
        for base in [1e0, 1e3, 1e6, 1e9] {
            let mutable a = TimeArshaler { base: base }
            {
                let err = a.unmarshal(in)
                if err == nil {
                    {
                        let (n, err) = jsonwire::consume_number(in)
                        if err != nil or n != in.length() {
                            t.common.fatalf("parseTime(%q) error is nil for invalid JSON number", in)
                        }
                    }
                }
            }
        }
    })
}

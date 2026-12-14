// Copyright 2014 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// Translated from go1.27.5 src/time/zoneinfo_test.go
module time_test

import errors
import fmt
import internal.testenv
import os
import reflect
import testing
import time
import unsafe as _

function init() {
    if time::zoneinfo_for_testing() != nil {
        panic(fmt::errorf("zoneinfo initialized before first LoadLocation"))
    }
}

//go:linkname test_env_var_usage time.TestEnvVarUsage
export function test_env_var_usage(mutable t: &testing::T) {
    time::reset_zoneinfo_for_testing()
    const TEST_ZONEINFO = "foo.zip"
    const ENV = "ZONEINFO"
    t.setenv(ENV, TEST_ZONEINFO)
    time::load_location("Asia/Jerusalem")
    defer time::reset_zoneinfo_for_testing()
    {
        let zoneinfo = time::zoneinfo_for_testing()
        if TEST_ZONEINFO != *zoneinfo {
            t.errorf("zoneinfo does not match env variable: got %q want %q", *zoneinfo, TEST_ZONEINFO)
        }
    }
}

//go:linkname test_bad_location_err_msg time.TestBadLocationErrMsg
export function test_bad_location_err_msg(mutable t: &testing::T) {
    time::reset_zoneinfo_for_testing()
    let loc = "Asia/SomethingNotExist"
    let want = errors::new("unknown time zone " + loc)
    let (_, err) = time::load_location(loc)
    if err.error() != want.error() {
        t.errorf("LoadLocation(%q) error = %v; want %v", loc, err, want)
    }
}

//go:linkname test_load_location_validates_names time.TestLoadLocationValidatesNames
export function test_load_location_validates_names(mutable t: &testing::T) {
    time::reset_zoneinfo_for_testing()
    const ENV = "ZONEINFO"
    t.setenv(ENV, "")
    let bad = ["/usr/foo/Foo", "\\UNC\foo", "..", "a.."]
    for v in bad {
        let (_, err) = time::load_location(v)
        if err != time::err_location {
            t.errorf("LoadLocation(%q) error = %v; want ErrLocation", v, err)
        }
    }
}

//go:linkname test_version3 time.TestVersion3
export function test_version3(mutable t: &testing::T) {
    let undo = time::disable_platform_sources()
    defer undo()
    let (_, err) = time::load_location("Asia/Jerusalem")
    if err != nil {
        t.fatal(err)
    }
}

//go:linkname test_first_zone time.TestFirstZone
// Test that we get the correct results for times before the first
// transition time. To do this we explicitly check early dates in a
// couple of specific timezones.
export function test_first_zone(mutable t: &testing::T) {
    let undo = time::disable_platform_sources()
    defer undo()
    const FORMAT = "Mon, 02 Jan 2006 15:04:05 -0700 (MST)"
    let tests: [struct { zone: string, unix: int64, want1: string, want2: string }] = [struct { zone: string, unix: int64, want1: string, want2: string } {
        zone: "PST8PDT",
        unix: -1633269601,
        want1: "Sun, 31 Mar 1918 01:59:59 -0800 (PST)",
        want2: "Sun, 31 Mar 1918 03:00:00 -0700 (PDT)",
    }, struct { zone: string, unix: int64, want1: string, want2: string } {
        zone: "Pacific/Fakaofo",
        unix: 1325242799,
        want1: "Thu, 29 Dec 2011 23:59:59 -1100 (-11)",
        want2: "Sat, 31 Dec 2011 00:00:00 +1300 (+13)",
    }]
    for test in tests {
        let (z, err) = time::load_location(test.zone)
        if err != nil {
            t.fatal(err)
        }
        let mutable s = time::unix(test.unix, 0).in(z).format(FORMAT)
        if s != test.want1 {
            t.errorf("for %s %d got %q want %q", test.zone, test.unix, s, test.want1)
        }
        s = time::unix(test.unix + 1, 0).in(z).format(FORMAT)
        if s != test.want2 {
            t.errorf("for %s %d got %q want %q", test.zone, test.unix, s, test.want2)
        }
    }
}

//go:linkname test_location_names time.TestLocationNames
export function test_location_names(mutable t: &testing::T) {
    if time::local.string() != "Local" {
        t.errorf("invalid Local location name: got %q want \"Local\"", time::local)
    }
    if time::utc.string() != "UTC" {
        t.errorf("invalid UTC location name: got %q want \"UTC\"", time::utc)
    }
}

//go:linkname test_load_location_from_tz_data time.TestLoadLocationFromTZData
export function test_load_location_from_tz_data(mutable t: &testing::T) {
    let undo = time::disable_platform_sources()
    defer undo()
    const LOCATION_NAME = "Asia/Jerusalem"
    let (reference, mutable err) = time::load_location(LOCATION_NAME)
    if err != nil {
        t.fatal(err)
    }
    let (goroot_source, ok) = time::goroot_zone_source(testenv::goroot(t))
    if not ok {
        t.fatal("Failed to locate tzinfo source in GOROOT.")
    }
    let mutable tzinfo: any = any::zero()
    (tzinfo, err) = time::load_tzinfo(LOCATION_NAME, goroot_source)
    if err != nil {
        t.fatal(err)
    }
    let mutable sample: &time::Location = nil
    (sample, err) = time::load_location_from_tz_data(LOCATION_NAME, tzinfo)
    if err != nil {
        t.fatal(err)
    }
    if not reflect::deep_equal(reference, sample) {
        t.errorf("return values of LoadLocationFromTZData and LoadLocation don't match")
    }
}

//go:linkname test_early_location time.TestEarlyLocation
// Issue 30099.
export function test_early_location(mutable t: &testing::T) {
    let undo = time::disable_platform_sources()
    defer undo()
    const LOC_NAME = "America/New_York"
    let (loc, err) = time::load_location(LOC_NAME)
    if err != nil {
        t.fatal(err)
    }
    let d = time::date(1900, time::JANUARY, 1, 0, 0, 0, 0, loc)
    let (tz_name, tz_offset) = d.zone()
    {
        let want = "EST"
        if tz_name != want {
            t.errorf("Zone name == %s, want %s", tz_name, want)
        }
    }
    {
        let want = -18000
        if tz_offset != want {
            t.errorf("Zone offset == %d, want %d", tz_offset, want)
        }
    }
}

//go:linkname test_malformed_tz_data time.TestMalformedTZData
export function test_malformed_tz_data(mutable t: &testing::T) {
    let issue29437 = "TZif\x00000000000000000\x00\x00\x00\x01\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00\x0000"
    let (_, err) = time::load_location_from_tz_data("abc", issue29437 as [byte])
    if err == nil {
        t.error("expected error, got none")
    }
}

//go:linkname slim_tests time.slimTests
let slim_tests: [struct { zone_name: string, file_name: string, date: (&time::Location) -> time::Time, want_name: string, want_offset: integer }] = [struct { zone_name: string, file_name: string, date: (&time::Location) -> time::Time, want_name: string, want_offset: integer } {
    zone_name: "Europe/Berlin",
    file_name: "2020b_Europe_Berlin",
    date: function(loc: &time::Location) -> time::Time {
        return time::date(2020, time::OCTOBER, 29, 15, 30, 0, 0, loc)
    },
    want_name: "CET",
    want_offset: 3600,
}, struct { zone_name: string, file_name: string, date: (&time::Location) -> time::Time, want_name: string, want_offset: integer } {
    zone_name: "America/Nuuk",
    file_name: "2021a_America_Nuuk",
    date: function(loc: &time::Location) -> time::Time {
        return time::date(2020, time::OCTOBER, 29, 15, 30, 0, 0, loc)
    },
    want_name: "-03",
    want_offset: -10800,
}, struct { zone_name: string, file_name: string, date: (&time::Location) -> time::Time, want_name: string, want_offset: integer } {
    zone_name: "Asia/Gaza",
    file_name: "2021a_Asia_Gaza",
    date: function(loc: &time::Location) -> time::Time {
        return time::date(2020, time::OCTOBER, 29, 15, 30, 0, 0, loc)
    },
    want_name: "EET",
    want_offset: 7200,
}, struct { zone_name: string, file_name: string, date: (&time::Location) -> time::Time, want_name: string, want_offset: integer } {
    zone_name: "Europe/Dublin",
    file_name: "2021a_Europe_Dublin",
    date: function(loc: &time::Location) -> time::Time {
        return time::date(2021, time::APRIL, 2, 11, 12, 13, 0, loc)
    },
    want_name: "IST",
    want_offset: 3600,
}]

//go:linkname test_load_location_from_tz_data_slim time.TestLoadLocationFromTZDataSlim
export function test_load_location_from_tz_data_slim(mutable t: &testing::T) {
    for test in slim_tests {
        let (tz_data, mutable err) = os::read_file("testdata/" + test.file_name)
        if err != nil {
            t.error(err)
            continue
        }
        let mutable reference: &time::Location = nil
        (reference, err) = time::load_location_from_tz_data(test.zone_name, tz_data)
        if err != nil {
            t.error(err)
            continue
        }
        let d = test.date(reference)
        let (tz_name, tz_offset) = d.zone()
        if tz_name != test.want_name {
            t.errorf("Zone name == %s, want %s", tz_name, test.want_name)
        }
        if tz_offset != test.want_offset {
            t.errorf("Zone offset == %d, want %d", tz_offset, test.want_offset)
        }
    }
}

//go:linkname test_tzset time.TestTzset
export function test_tzset(mutable t: &testing::T) {
    for test in [struct { in_str: string, in_end: int64, in_sec: int64, name: string, off: integer, start: int64, end: int64, is_dst: boolean, ok: boolean } {
        in_str: "",
        in_end: 0,
        in_sec: 0,
        name: "",
        off: 0,
        start: 0,
        end: 0,
        is_dst: false,
        ok: false,
    }, struct { in_str: string, in_end: int64, in_sec: int64, name: string, off: integer, start: int64, end: int64, is_dst: boolean, ok: boolean } {
        in_str: "PST8PDT,M3.2.0,M11.1.0",
        in_end: 0,
        in_sec: 2159200800,
        name: "PDT",
        off: -7 * 60 * 60,
        start: 2152173600,
        end: 2172733200,
        is_dst: true,
        ok: true,
    }, struct { in_str: string, in_end: int64, in_sec: int64, name: string, off: integer, start: int64, end: int64, is_dst: boolean, ok: boolean } {
        in_str: "PST8PDT,M3.2.0,M11.1.0",
        in_end: 0,
        in_sec: 2152173599,
        name: "PST",
        off: -8 * 60 * 60,
        start: 2145916800,
        end: 2152173600,
        is_dst: false,
        ok: true,
    }, struct { in_str: string, in_end: int64, in_sec: int64, name: string, off: integer, start: int64, end: int64, is_dst: boolean, ok: boolean } {
        in_str: "PST8PDT,M3.2.0,M11.1.0",
        in_end: 0,
        in_sec: 2152173600,
        name: "PDT",
        off: -7 * 60 * 60,
        start: 2152173600,
        end: 2172733200,
        is_dst: true,
        ok: true,
    }, struct { in_str: string, in_end: int64, in_sec: int64, name: string, off: integer, start: int64, end: int64, is_dst: boolean, ok: boolean } {
        in_str: "PST8PDT,M3.2.0,M11.1.0",
        in_end: 0,
        in_sec: 2152173601,
        name: "PDT",
        off: -7 * 60 * 60,
        start: 2152173600,
        end: 2172733200,
        is_dst: true,
        ok: true,
    }, struct { in_str: string, in_end: int64, in_sec: int64, name: string, off: integer, start: int64, end: int64, is_dst: boolean, ok: boolean } {
        in_str: "PST8PDT,M3.2.0,M11.1.0",
        in_end: 0,
        in_sec: 2172733199,
        name: "PDT",
        off: -7 * 60 * 60,
        start: 2152173600,
        end: 2172733200,
        is_dst: true,
        ok: true,
    }, struct { in_str: string, in_end: int64, in_sec: int64, name: string, off: integer, start: int64, end: int64, is_dst: boolean, ok: boolean } {
        in_str: "PST8PDT,M3.2.0,M11.1.0",
        in_end: 0,
        in_sec: 2172733200,
        name: "PST",
        off: -8 * 60 * 60,
        start: 2172733200,
        end: 2177452800,
        is_dst: false,
        ok: true,
    }, struct { in_str: string, in_end: int64, in_sec: int64, name: string, off: integer, start: int64, end: int64, is_dst: boolean, ok: boolean } {
        in_str: "PST8PDT,M3.2.0,M11.1.0",
        in_end: 0,
        in_sec: 2172733201,
        name: "PST",
        off: -8 * 60 * 60,
        start: 2172733200,
        end: 2177452800,
        is_dst: false,
        ok: true,
    }, struct { in_str: string, in_end: int64, in_sec: int64, name: string, off: integer, start: int64, end: int64, is_dst: boolean, ok: boolean } {
        in_str: "PST8PDT,M3.2.0,M11.1.0",
        in_end: 0,
        in_sec: 2235632400,
        name: "PST",
        off: -8 * 60 * 60,
        start: 2235632400,
        end: 2240611200,
        is_dst: false,
        ok: true,
    }, struct { in_str: string, in_end: int64, in_sec: int64, name: string, off: integer, start: int64, end: int64, is_dst: boolean, ok: boolean } {
        in_str: "PST8PDT,M3.2.0,M11.1.0",
        in_end: 0,
        in_sec: 2240568000,
        name: "PST",
        off: -8 * 60 * 60,
        start: 2235632400,
        end: 2240611200,
        is_dst: false,
        ok: true,
    }, struct { in_str: string, in_end: int64, in_sec: int64, name: string, off: integer, start: int64, end: int64, is_dst: boolean, ok: boolean } {
        in_str: "KST-9",
        in_end: 592333200,
        in_sec: 1677246697,
        name: "KST",
        off: 9 * 60 * 60,
        start: 592333200,
        end: (1 << 63) - 1,
        is_dst: false,
        ok: true,
    }] {
        let (name, off, start, end, is_dst, ok) = time::tzset(test.in_str, test.in_end, test.in_sec)
        if name != test.name or off != test.off or start != test.start or end != test.end or is_dst != test.is_dst or ok != test.ok {
            t.errorf("tzset(%q, %d, %d) = %q, %d, %d, %d, %t, %t, want %q, %d, %d, %d, %t, %t", test.in_str, test.in_end, test.in_sec, name, off, start, end, is_dst, ok, test.name, test.off, test.start, test.end, test.is_dst, test.ok)
        }
    }
}

//go:linkname test_tzset_name time.TestTzsetName
export function test_tzset_name(mutable t: &testing::T) {
    for test in [
        struct { in: string, name: string, out: string, ok: boolean } { in: "", name: "", out: "", ok: false },
        struct { in: string, name: string, out: string, ok: boolean } { in: "X", name: "", out: "", ok: false },
        struct { in: string, name: string, out: string, ok: boolean } { in: "PST", name: "PST", out: "", ok: true },
        struct { in: string, name: string, out: string, ok: boolean } { in: "PST8PDT", name: "PST", out: "8PDT", ok: true },
        struct { in: string, name: string, out: string, ok: boolean } { in: "PST-08", name: "PST", out: "-08", ok: true },
        struct { in: string, name: string, out: string, ok: boolean } { in: "<A+B>+08", name: "A+B", out: "+08", ok: true }
    ] {
        let (name, out, ok) = time::tzset_name(test.in)
        if name != test.name or out != test.out or ok != test.ok {
            t.errorf("tzsetName(%q) = %q, %q, %t, want %q, %q, %t", test.in, name, out, ok, test.name, test.out, test.ok)
        }
    }
}

//go:linkname test_tzset_offset time.TestTzsetOffset
export function test_tzset_offset(mutable t: &testing::T) {
    for test in [struct { in: string, off: integer, out: string, ok: boolean } { in: "", off: 0, out: "", ok: false }, struct { in: string, off: integer, out: string, ok: boolean } { in: "X", off: 0, out: "", ok: false }, struct { in: string, off: integer, out: string, ok: boolean } { in: "+", off: 0, out: "", ok: false }, struct { in: string, off: integer, out: string, ok: boolean } { in: "+08", off: 8 * 60 * 60, out: "", ok: true }, struct { in: string, off: integer, out: string, ok: boolean } {
        in: "-01:02:03",
        off: -1 * 60 * 60 - 2 * 60 - 3,
        out: "",
        ok: true,
    }, struct { in: string, off: integer, out: string, ok: boolean } { in: "01", off: 1 * 60 * 60, out: "", ok: true }, struct { in: string, off: integer, out: string, ok: boolean } { in: "100", off: 100 * 60 * 60, out: "", ok: true }, struct { in: string, off: integer, out: string, ok: boolean } { in: "1000", off: 0, out: "", ok: false }, struct { in: string, off: integer, out: string, ok: boolean } { in: "8PDT", off: 8 * 60 * 60, out: "PDT", ok: true }] {
        let (off, out, ok) = time::tzset_offset(test.in)
        if off != test.off or out != test.out or ok != test.ok {
            t.errorf("tzsetName(%q) = %d, %q, %t, want %d, %q, %t", test.in, off, out, ok, test.off, test.out, test.ok)
        }
    }
}

//go:linkname test_tzset_rule time.TestTzsetRule
export function test_tzset_rule(mutable t: &testing::T) {
    for test in [struct { in: string, r: any, out: string, ok: boolean } { in: "", r: time::Rule {}, out: "", ok: false }, struct { in: string, r: any, out: string, ok: boolean } { in: "X", r: time::Rule {}, out: "", ok: false }, struct { in: string, r: any, out: string, ok: boolean } {
        in: "J10",
        r: time::Rule { kind: time::rule_julian, day: 10, time: 2 * 60 * 60 },
        out: "",
        ok: true,
    }, struct { in: string, r: any, out: string, ok: boolean } {
        in: "20",
        r: time::Rule { kind: time::rule_doy, day: 20, time: 2 * 60 * 60 },
        out: "",
        ok: true,
    }, struct { in: string, r: any, out: string, ok: boolean } {
        in: "M1.2.3",
        r: time::Rule { kind: time::rule_month_week_day, mon: 1, week: 2, day: 3, time: 2 * 60 * 60 },
        out: "",
        ok: true,
    }, struct { in: string, r: any, out: string, ok: boolean } {
        in: "30/03:00:00",
        r: time::Rule { kind: time::rule_doy, day: 30, time: 3 * 60 * 60 },
        out: "",
        ok: true,
    }, struct { in: string, r: any, out: string, ok: boolean } {
        in: "M4.5.6/03:00:00",
        r: time::Rule { kind: time::rule_month_week_day, mon: 4, week: 5, day: 6, time: 3 * 60 * 60 },
        out: "",
        ok: true,
    }, struct { in: string, r: any, out: string, ok: boolean } { in: "M4.5.7/03:00:00", r: time::Rule {}, out: "", ok: false }, struct { in: string, r: any, out: string, ok: boolean } {
        in: "M4.5.6/-04",
        r: time::Rule { kind: time::rule_month_week_day, mon: 4, week: 5, day: 6, time: -4 * 60 * 60 },
        out: "",
        ok: true,
    }] {
        let (r, out, ok) = time::tzset_rule(test.in)
        if r != test.r or out != test.out or ok != test.ok {
            t.errorf("tzsetName(%q) = %#v, %q, %t, want %#v, %q, %t", test.in, r, out, ok, test.r, test.out, test.ok)
        }
    }
}

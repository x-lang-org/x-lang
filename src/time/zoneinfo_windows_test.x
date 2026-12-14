// Copyright 2013 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// Translated from go1.27.5 src/time/zoneinfo_windows_test.go
module time_test

import internal.syscall.windows.registry
import testing
import time as .
import unsafe as _

//go:linkname test_zone_abbr time.testZoneAbbr
function test_zone_abbr(mutable t: &testing::T) {
    let mutable t1 = now()
    t1 = date(t1.year(), t1.month(), t1.day(), t1.hour(), t1.minute(), t1.second(), 0, t1.location())
    let (t2, err) = parse(RFC1123, t1.format(RFC1123))
    if err != nil {
        t.fatalf("Parse failed: %v", err)
    }
    if t1 != t2 {
        t.fatalf("t1 (%v) is not equal to t2 (%v)", t1, t2)
    }
}

//go:linkname test_us_pacific_zone_abbr time.TestUSPacificZoneAbbr
export function test_us_pacific_zone_abbr(t: &testing::T) {
    force_us_pacific_from_tzi_for_testing()
    defer force_us_pacific_for_testing()
    test_zone_abbr(t)
}

//go:linkname test_aus_zone_abbr time.TestAusZoneAbbr
export function test_aus_zone_abbr(t: &testing::T) {
    force_aus_from_tzi_for_testing()
    defer force_us_pacific_for_testing()
    test_zone_abbr(t)
}

//go:linkname test_to_english_name time.TestToEnglishName
export function test_to_english_name(mutable t: &testing::T) {
    const WANT = "Central Europe Standard Time"
    let (k, mutable err) = registry::open_key(registry::LOCAL_MACHINE, "SOFTWARE\\Microsoft\\Windows NT\\CurrentVersion\\Time Zones\\" + WANT, registry::READ)
    if err != nil {
        t.fatalf("cannot open CEST time zone information from registry: %s", err)
    }
    defer k.close()
    let mutable std: string = ""
    let mutable dlt: string = ""
    (std, err) = k.get_mui_string_value("MUI_Std")
    if err == nil {
        (dlt, err) = k.get_mui_string_value("MUI_Dlt")
    }
    if err != nil {
        {
            (std, _, err) = k.get_string_value("Std")
            if err != nil {
                t.fatalf("cannot read CEST Std registry key: %s", err)
            }
        }
        {
            (dlt, _, err) = k.get_string_value("Dlt")
            if err != nil {
                t.fatalf("cannot read CEST Dlt registry key: %s", err)
            }
        }
    }
    let mutable name: any = any::zero()
    (name, err) = to_english_name(std, dlt)
    if err != nil {
        t.fatalf("toEnglishName failed: %s", err)
    }
    if name != WANT {
        t.fatalf("english name: %q, want: %q", name, WANT)
    }
}

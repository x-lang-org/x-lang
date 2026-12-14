// Copyright 2020 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.
//go:build unix && !ios && !android

// Translated from go1.27.5 src/time/zoneinfo_unix_test.go
module time_test

import os
import testing
import time
import unsafe as _

//go:linkname test_env_tz_usage time.TestEnvTZUsage
export function test_env_tz_usage(mutable t: &testing::T) {
    const ENV = "TZ"
    let (tz, ok) = os::lookup_env(ENV)
    if not ok {
        defer os::unsetenv(ENV)
    } else {
        defer os::setenv(ENV, tz)
    }
    defer time::force_us_pacific_for_testing()
    let mutable local_zone_name = "Local"
    {
        let (_, err) = os::stat("/etc/localtime")
        if os::is_not_exist(err) {
            local_zone_name = "UTC"
        }
    }
    let cases: [struct { nil_flag: boolean, tz: string, local: string }] = [
        struct { nil_flag: boolean, tz: string, local: string } { nil_flag: true, tz: "", local: local_zone_name },
        struct { nil_flag: boolean, tz: string, local: string } { nil_flag: false, tz: "", local: "UTC" },
        struct { nil_flag: boolean, tz: string, local: string } { nil_flag: false, tz: ":", local: "UTC" },
        struct { nil_flag: boolean, tz: string, local: string } { nil_flag: false, tz: "Asia/Shanghai", local: "Asia/Shanghai" },
        struct { nil_flag: boolean, tz: string, local: string } { nil_flag: false, tz: ":Asia/Shanghai", local: "Asia/Shanghai" },
        struct { nil_flag: boolean, tz: string, local: string } { nil_flag: false, tz: "/etc/localtime", local: local_zone_name },
        struct { nil_flag: boolean, tz: string, local: string } { nil_flag: false, tz: ":/etc/localtime", local: local_zone_name }
    ]
    for c in cases {
        time::reset_local_once_for_test()
        if c.nil_flag {
            os::unsetenv(ENV)
        } else {
            os::setenv(ENV, c.tz)
        }
        if time::local.string() != c.local {
            t.errorf("invalid Local location name for %q: got %q want %q", c.tz, time::local, c.local)
        }
    }
    time::reset_local_once_for_test()
    let path = "/usr/share/zoneinfo/Asia/Shanghai"
    os::setenv(ENV, path)
    {
        let (_, err) = os::stat(path)
        if os::is_not_exist(err) {
            if time::local.string() != "UTC" {
                t.errorf("invalid path should fallback to UTC: got %q want \"UTC\"", time::local)
            }
            return
        }
    }
    if time::local.string() != path {
        t.errorf("custom path should lead to path itself: got %q want %q", time::local, path)
    }
    let time_in_utc = time::date(2009, 1, 1, 12, 0, 0, 0, time::utc)
    let same_time_in_shanghai = time::date(2009, 1, 1, 20, 0, 0, 0, time::local)
    if not time_in_utc.equal(same_time_in_shanghai) {
        t.errorf("invalid timezone: got %q want %q", time_in_utc, same_time_in_shanghai)
    }
    time::reset_local_once_for_test()
    os::setenv(ENV, ":" + path)
    if time::local.string() != path {
        t.errorf("custom path should lead to path itself: got %q want %q", time::local, path)
    }
    time::reset_local_once_for_test()
    os::setenv(ENV, path[..<path.length() - 1])
    if time::local.string() != "UTC" {
        t.errorf("invalid path should fallback to UTC: got %q want \"UTC\"", time::local)
    }
}

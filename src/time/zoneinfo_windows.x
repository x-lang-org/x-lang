// Copyright 2009 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// Translated from go1.27.5 src/time/zoneinfo_windows.go
module time

import errors
import internal.syscall.windows.registry
import syscall
import unsafe as _

//go:linkname platform_zone_sources time.platformZoneSources
let mutable platform_zone_sources: [string]

//go:linkname match_zone_key time.matchZoneKey
// match_zone_key checks if stdname and dstname match the corresponding key
// values "MUI_Std" and "MUI_Dlt" or "Std" and "Dlt" in the kname key stored
// under the open registry key zones.
function match_zone_key(zones: registry::Key, kname: string, stdname: string, dstname: string) -> (boolean, Error) {
    let (k, mutable err) = registry::open_key(zones, kname, registry::READ)
    if err != nil {
        return (false, err)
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
                return (false, err)
            }
        }
        {
            (dlt, _, err) = k.get_string_value("Dlt")
            if err != nil {
                return (false, err)
            }
        }
    }
    if std != stdname {
        return (false, nil)
    }
    if dlt != dstname and dstname != stdname {
        return (false, nil)
    }
    return (true, nil)
}

//go:linkname to_english_name time.toEnglishName
// to_english_name searches the registry for an English name of a time zone
// whose zone names are stdname and dstname and returns the English name.
function to_english_name(stdname: string, dstname: string) -> (string, Error) {
    let (k, mutable err) = registry::open_key(registry::LOCAL_MACHINE, "SOFTWARE\\Microsoft\\Windows NT\\CurrentVersion\\Time Zones", registry::ENUMERATE_SUB_KEYS | registry::QUERY_VALUE)
    if err != nil {
        return ("", err)
    }
    defer k.close()
    let mutable names: [string] = nil
    (names, err) = k.read_sub_key_names()
    if err != nil {
        return ("", err)
    }
    for name in names {
        let (matched, err) = match_zone_key(k, name, stdname, dstname)
        if err == nil and matched {
            return (name, nil)
        }
    }
    return ("", errors::new("English name for time zone \"" + stdname + "\" not found in registry"))
}

//go:linkname extract_caps time.extractCAPS
// extract_caps extracts capital letters from description desc.
function extract_caps(desc: string) -> string {
    let mutable short: [character] = nil
    for c in desc {
        if 'A' <= c and c <= 'Z' {
            short = short.appending(c)
        }
    }
    return short as string
}

// abbrev returns the abbreviations to use for the given zone z.
function abbrev(z: &syscall::Timezoneinformation) -> (string, string) {
    let std_name = syscall::utf16_to_string(z.standard_name[..])
    let (mutable a, mutable ok) = abbrs[std_name]
    if not ok {
        let dst_name = syscall::utf16_to_string(z.daylight_name[..])
        let (english_name, err) = to_english_name(std_name, dst_name)
        if err == nil {
            (a, ok) = abbrs[english_name]
            if ok {
                return (a.std, a.dst)
            }
        }
        return (extract_caps(std_name), extract_caps(dst_name))
    }
    return (a.std, a.dst)
}

//go:linkname pseudo_unix time.pseudoUnix
// pseudo_unix returns the pseudo-Unix time (seconds since Jan 1 1970 *LOCAL TIME*)
// denoted by the system date+time d in the given year.
// It is up to the caller to convert this local time into a UTC-based time.
function pseudo_unix(year: integer, d: &syscall::Systemtime) -> int64 {
    let mutable day = 1
    let mutable t = date(year, d.month as Month, day, d.hour as integer, d.minute as integer, d.second as integer, 0, utc)
    let mutable i = (d.day_of_week as integer) - (t.weekday() as integer)
    if i < 0 {
        i += 7
    }
    day += i
    {
        let week = (d.day as integer) - 1
        if week < 4 {
            day += week * 7
        } else {
            day += 4 * 7
            if day > days_in(d.month as Month, year) {
                day -= 7
            }
        }
    }
    return t.sec() + ((day - 1) as int64) * SECONDS_PER_DAY + INTERNAL_TO_UNIX
}

//go:linkname init_local_from_tzi time.initLocalFromTZI
function init_local_from_tzi(mutable i: &syscall::Timezoneinformation) {
    let mutable l = &local_loc
    l.name = "Local"
    let mutable nzone = 1
    if i.standard_date.month > 0 {
        nzone += 1
    }
    l.zone = ([Zone])::with_length(nzone)
    let (stdname, dstname) = abbrev(i)
    let mutable std = &l.zone[0]
    std.name = stdname
    if nzone == 1 {
        std.offset = -(i.bias as integer) * 60
        l.cache_start = ALPHA
        l.cache_end = OMEGA
        l.cache_zone = std
        l.tx = ([ZoneTrans])::with_length(1)
        l.tx[0].when = l.cache_start
        l.tx[0].index = 0
        return
    }
    std.offset = -((i.bias + i.standard_bias) as integer) * 60
    let mutable dst = &l.zone[1]
    dst.name = dstname
    dst.offset = -((i.bias + i.daylight_bias) as integer) * 60
    dst.is_dst = true
    let mutable d0 = &i.standard_date
    let mutable d1 = &i.daylight_date
    let mutable i0 = 0
    let mutable i1 = 1
    if d0.month > d1.month {
        (d0, d1) = (d1, d0)
        (i0, i1) = (i1, i0)
    }
    l.tx = ([ZoneTrans])::with_length(400)
    let t = now().utc()
    let year = t.year()
    let mutable txi = 0
    {
        let mutable y = year - 100
        while y < year + 100 {
            let mutable tx = &l.tx[txi]
            tx.when = pseudo_unix(y, d0) - (l.zone[i1].offset as int64)
            tx.index = i0 as uint8
            txi += 1
            tx = &l.tx[txi]
            tx.when = pseudo_unix(y, d1) - (l.zone[i0].offset as int64)
            tx.index = i1 as uint8
            txi += 1
            y += 1
        }
    }
}

//go:linkname us_pacific time.usPacific
let us_pacific = syscall::Timezoneinformation {
    bias: 8 * 60,
    standard_name: ([uint16; 32]) { 'P', 'a', 'c', 'i', 'f', 'i', 'c', ' ', 'S', 't', 'a', 'n', 'd', 'a', 'r', 'd', ' ', 'T', 'i', 'm', 'e' },
    standard_date: syscall::Systemtime { month: 11, day: 1, hour: 2 },
    daylight_name: ([uint16; 32]) { 'P', 'a', 'c', 'i', 'f', 'i', 'c', ' ', 'D', 'a', 'y', 'l', 'i', 'g', 'h', 't', ' ', 'T', 'i', 'm', 'e' },
    daylight_date: syscall::Systemtime { month: 3, day: 2, hour: 2 },
    daylight_bias: -60,
}

let aus = syscall::Timezoneinformation {
    bias: -10 * 60,
    standard_name: ([uint16; 32]) { 'A', 'U', 'S', ' ', 'E', 'a', 's', 't', 'e', 'r', 'n', ' ', 'S', 't', 'a', 'n', 'd', 'a', 'r', 'd', ' ', 'T', 'i', 'm', 'e' },
    standard_date: syscall::Systemtime { month: 4, day: 1, hour: 3 },
    daylight_name: ([uint16; 32]) { 'A', 'U', 'S', ' ', 'E', 'a', 's', 't', 'e', 'r', 'n', ' ', 'D', 'a', 'y', 'l', 'i', 'g', 'h', 't', ' ', 'T', 'i', 'm', 'e' },
    daylight_date: syscall::Systemtime { month: 10, day: 1, hour: 2 },
    daylight_bias: -60,
}

//go:linkname init_local time.initLocal
function init_local() {
    let mutable i = syscall::Timezoneinformation {}
    {
        let (_, err) = syscall::get_time_zone_information(&i)
        if err != nil {
            local_loc.name = "UTC"
            return
        }
    }
    init_local_from_tzi(&i)
}

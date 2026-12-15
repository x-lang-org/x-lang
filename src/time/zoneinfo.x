// Copyright 2011 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// X 0.0.1 — src/time/zoneinfo.x
module time

import errors
import sync
import syscall
import unsafe as _

// A Location maps time instants to the zone in use at that time.
// Typically, the Location represents the collection of time offsets
// in use in a geographical area. For many Locations the time offset varies
// depending on whether daylight savings time is in use at the time instant.
// Location is used to provide a time zone in a printed Time value and for
// calculations involving intervals that may cross daylight savings time
// boundaries.
export struct Location {
    name: string,
    zone: [Zone],
    tx: [ZoneTrans],
    extend: string,
    cache_start: int64,
    cache_end: int64,
    cache_zone: &Zone,
}

// A zone represents a single time zone such as CET.
struct Zone {
    name: string,
    offset: integer,
    is_dst: boolean,
}

// A zoneTrans represents a single time zone transition.
struct ZoneTrans {
    when: int64,
    index: uint8,
    isstd: boolean,
    isutc: boolean,
}

const ALPHA = -1 << 63

const OMEGA = (1 << 63) - 1

//x:linkname utc time.UTC
// utc represents Universal Coordinated Time (UTC).
export let utc: &Location = &utc_loc

//x:linkname utc_loc time.utcLoc
// utc_loc is separate so that get can refer to &utcLoc
// and ensure that it never returns a nil *Location,
// even if a badly behaved client has changed UTC.
let mutable utc_loc = Location { name: "UTC" }

//x:linkname local time.Local
// local represents the system's local time zone.
// On Unix systems, Local consults the TZ environment
// variable to find the time zone to use. No TZ means
// use the system default /etc/localtime.
// TZ="" means use UTC.
// TZ="foo" means use file foo in the system timezone directory.
export let mutable local: &Location = &local_loc

//x:linkname local_loc time.localLoc
// local_loc is separate so that initLocal can initialize
// it even if a client has changed Local.
let mutable local_loc: Location

//x:linkname local_once time.localOnce
let mutable local_once: sync::Once

function (l: &Location).get() -> &Location {
    if l == nil {
        return &utc_loc
    }
    if l == &local_loc {
        local_once.do(init_local)
    }
    return l
}

// Location.string returns a descriptive name for the time zone information,
// corresponding to the name argument to `load_location` or `fixed_zone`.
export function (mutable l: &Location).string() -> string {
    return l.get().name
}

//x:linkname unnamed_fixed_zones time.unnamedFixedZones
let mutable unnamed_fixed_zones: [&Location]

//x:linkname unnamed_fixed_zones_once time.unnamedFixedZonesOnce
let mutable unnamed_fixed_zones_once: sync::Once

//x:linkname fixed_zone time.FixedZone
// fixed_zone returns a `Location` that always uses
// the given zone name and offset (seconds east of UTC).
export function fixed_zone(name: string, offset: integer) -> &Location {
    // Most calls to FixedZone have an unnamed zone with an offset by the hour.
    // Optimize for that case by returning the same *Location for a given hour.
    const HOURS_BEFORE_UTC = 12
    const HOURS_AFTER_UTC = 14
    let hour = offset / 60 / 60
    if name == "" and -HOURS_BEFORE_UTC <= hour and hour <= +HOURS_AFTER_UTC and hour * 60 * 60 == offset {
        unnamed_fixed_zones_once.do(function() {
            unnamed_fixed_zones = ([&Location])::with_length(HOURS_BEFORE_UTC + 1 + HOURS_AFTER_UTC)
            {
                let mutable hr = -HOURS_BEFORE_UTC
                while hr <= +HOURS_AFTER_UTC {
                    unnamed_fixed_zones[hr + HOURS_BEFORE_UTC] = fixed_zone_inner("", hr * 60 * 60)
                    hr += 1
                }
            }
        })
        return unnamed_fixed_zones[hour + HOURS_BEFORE_UTC]
    }
    return fixed_zone_inner(name, offset)
}

//x:linkname fixed_zone_inner time.fixedZone
function fixed_zone_inner(name: string, offset: integer) -> &Location {
    let mutable l = &Location {
        name: name,
        zone: [Zone { name: name, offset: offset, is_dst: false }],
        tx: [ZoneTrans { when: ALPHA, index: 0, isstd: false, isutc: false }],
        cache_start: ALPHA,
        cache_end: OMEGA,
    }
    l.cache_zone = &l.zone[0]
    return l
}

// Location.lookup returns information about the time zone in use at an
// instant in time expressed as seconds since January 1, 1970 00:00:00 UTC.
// The returned information gives the name of the zone (such as "CET"),
// the start and end times bracketing sec when that zone is in effect,
// the offset in seconds east of UTC (such as -5*60*60), and whether
// the daylight savings is being observed at that time.
function (mutable l: &Location).lookup(sec: int64) -> (string, integer, int64, int64, boolean) {
    let mutable name: string = ""
    let mutable offset: integer = 0
    let mutable start: int64 = 0
    let mutable end: int64 = 0
    let mutable is_dst: boolean = false
    l = l.get()
    if l.zone.length() == 0 {
        name = "UTC"
        offset = 0
        start = ALPHA
        end = OMEGA
        is_dst = false
        return (name, offset, start, end, is_dst)
    }
    {
        let zone = l.cache_zone
        if zone != nil and l.cache_start <= sec and sec < l.cache_end {
            name = zone.name
            offset = zone.offset
            start = l.cache_start
            end = l.cache_end
            is_dst = zone.is_dst
            return (name, offset, start, end, is_dst)
        }
    }
    if l.tx.length() == 0 or sec < l.tx[0].when {
        let zone = &l.zone[l.lookup_first_zone()]
        name = zone.name
        offset = zone.offset
        start = ALPHA
        if l.tx.length() > 0 {
            end = l.tx[0].when
        } else {
            end = OMEGA
        }
        is_dst = zone.is_dst
        return (name, offset, start, end, is_dst)
    }
    let tx = l.tx
    end = OMEGA
    let mutable lo = 0
    let mutable hi = tx.length()
    while hi - lo > 1 {
        let m = (((lo + hi) as uint) >> 1) as integer
        let lim = tx[m].when
        if sec < lim {
            end = lim
            hi = m
        } else {
            lo = m
        }
    }
    let zone = &l.zone[tx[lo].index]
    name = zone.name
    offset = zone.offset
    start = tx[lo].when
    is_dst = zone.is_dst
    if lo == tx.length() - 1 and l.extend != "" {
        {
            let (ename, eoffset, estart, eend, eis_dst, ok) = tzset_inner(l.extend, start, sec)
            if ok {
                return (ename, eoffset, estart, eend, eis_dst)
            }
        }
    }
    return (name, offset, start, end, is_dst)
}

// Location.lookup_first_zone returns the index of the time zone to use for times
// before the first transition time, or when there are no transition
// times.
// The reference implementation in localtime.c from
// https://www.iana.org/time-zones/repository/releases/tzcode2013g.tar.gz
// implements the following algorithm for these cases:
// 1. If the first zone is unused by the transitions, use it.
// 2. Otherwise, if there are transition times, and the first
// transition is to a zone in daylight time, find the first
// non-daylight-time zone before and closest to the first transition
// zone.
// 3. Otherwise, use the first zone that is not daylight time, if
// there is one.
// 4. Otherwise, use the first zone.
function (mutable l: &Location).lookup_first_zone() -> integer {
    if not l.first_zone_used() {
        return 0
    }
    if l.tx.length() > 0 and l.zone[l.tx[0].index].is_dst {
        {
            let mutable zi = (l.tx[0].index as integer) - 1
            while zi >= 0 {
                if not l.zone[zi].is_dst {
                    return zi
                }
                zi -= 1
            }
        }
    }
    for zi in 0..<l.zone.length() {
        if not l.zone[zi].is_dst {
            return zi
        }
    }
    return 0
}

// Location.first_zone_used reports whether the first zone is used by some
// transition.
function (l: &Location).first_zone_used() -> boolean {
    for tx in l.tx {
        if tx.index == 0 {
            return true
        }
    }
    return false
}

//x:linkname tzset_inner time.tzset
// tzset_inner takes a timezone string like the one found in the TZ environment
// variable, the time of the last time zone transition expressed as seconds
// since January 1, 1970 00:00:00 UTC, and a time expressed the same way.
// We call this a tzset string since in C the function tzset reads TZ.
// The return values are as for lookup, plus ok which reports whether the
// parse succeeded.
function tzset_inner(mutable s: string, last_tx_sec: int64, sec: int64) -> (string, integer, int64, int64, boolean, boolean) {
    let mutable ok: boolean = false
    let mutable std_name: string = ""
    let mutable dst_name: string = ""
    let mutable std_offset: integer = 0
    let mutable dst_offset: integer = 0
    (std_name, s, ok) = tzset_name_inner(s)
    if ok {
        (std_offset, s, ok) = tzset_offset_inner(s)
    }
    if not ok {
        return ("", 0, 0, 0, false, false)
    }
    std_offset = -std_offset
    if s.length() == 0 or s[0] == ',' {
        return (std_name, std_offset, last_tx_sec, OMEGA, false, true)
    }
    (dst_name, s, ok) = tzset_name_inner(s)
    if ok {
        if s.length() == 0 or s[0] == ',' {
            dst_offset = std_offset + SECONDS_PER_HOUR
        } else {
            (dst_offset, s, ok) = tzset_offset_inner(s)
            dst_offset = -dst_offset
        }
    }
    if not ok {
        return ("", 0, 0, 0, false, false)
    }
    if s.length() == 0 {
        s = ",M3.2.0,M11.1.0"
    }
    if s[0] != ',' and s[0] != ';' {
        return ("", 0, 0, 0, false, false)
    }
    s = s[1..]
    let mutable start_rule = Rule_inner {}
    let mutable end_rule = Rule_inner {}
    (start_rule, s, ok) = tzset_rule_inner(s)
    if not ok or s.length() == 0 or s[0] != ',' {
        return ("", 0, 0, 0, false, false)
    }
    s = s[1..]
    (end_rule, s, ok) = tzset_rule_inner(s)
    if not ok or s.length() > 0 {
        return ("", 0, 0, 0, false, false)
    }
    let (year, yday) = ((sec + UNIX_TO_INTERNAL_inner + INTERNAL_TO_ABSOLUTE) as AbsSeconds).days().year_yday()
    let ysec = (((yday - 1) * SECONDS_PER_DAY) as int64) + sec % SECONDS_PER_DAY
    let ystart = sec - ysec
    let mutable start_sec = tzrule_time(year, start_rule, std_offset) as int64
    let mutable end_sec = tzrule_time(year, end_rule, dst_offset) as int64
    let mutable dst_is_dst = true
    let mutable std_is_dst = false
    if end_sec < start_sec {
        (start_sec, end_sec) = (end_sec, start_sec)
        (std_name, dst_name) = (dst_name, std_name)
        (std_offset, dst_offset) = (dst_offset, std_offset)
        (std_is_dst, dst_is_dst) = (dst_is_dst, std_is_dst)
    }
    if ysec < start_sec {
        return (std_name, std_offset, ystart, start_sec + ystart, std_is_dst, true)
    } else if ysec >= end_sec {
        let mutable yend = ystart + 365 * SECONDS_PER_DAY
        if is_leap(year) {
            yend += SECONDS_PER_DAY
        }
        return (std_name, std_offset, end_sec + ystart, yend, std_is_dst, true)
    } else {
        return (dst_name, dst_offset, start_sec + ystart, end_sec + ystart, dst_is_dst, true)
    }
}

//x:linkname tzset_name_inner time.tzsetName
// tzset_name_inner returns the timezone name at the start of the tzset string s,
// and the remainder of s, and reports whether the parsing is OK.
function tzset_name_inner(s: string) -> (string, string, boolean) {
    if s.length() == 0 {
        return ("", "", false)
    }
    if s[0] != '<' {
        for (i, r) in s {
            when r is {
                '0' | '1' | '2' | '3' | '4' | '5' | '6' | '7' | '8' | '9' | ',' | '-' | '+' => {
                    if i < 3 {
                        return ("", "", false)
                    }
                    return (s[..<i], s[i..], true)
                }
            }
        }
        if s.length() < 3 {
            return ("", "", false)
        }
        return (s, "", true)
    } else {
        for (i, r) in s {
            if r == '>' {
                return (s[1..<i], s[i + 1..], true)
            }
        }
        return ("", "", false)
    }
}

//x:linkname tzset_offset_inner time.tzsetOffset
// tzset_offset_inner returns the timezone offset at the start of the tzset string s,
// and the remainder of s, and reports whether the parsing is OK.
// The timezone offset is returned as a number of seconds.
function tzset_offset_inner(mutable s: string) -> (integer, string, boolean) {
    let mutable ok: boolean = false
    if s.length() == 0 {
        return (0, "", false)
    }
    let mutable neg = false
    if s[0] == '+' {
        s = s[1..]
    } else if s[0] == '-' {
        s = s[1..]
        neg = true
    }
    let mutable hours: integer = 0
    (hours, s, ok) = tzset_num(s, 0, 24 * 7)
    if not ok {
        return (0, "", false)
    }
    let mutable off = hours * SECONDS_PER_HOUR
    if s.length() == 0 or s[0] != ':' {
        if neg {
            off = -off
        }
        return (off, s, true)
    }
    let mutable mins: integer = 0
    (mins, s, ok) = tzset_num(s[1..], 0, 59)
    if not ok {
        return (0, "", false)
    }
    off += mins * SECONDS_PER_MINUTE
    if s.length() == 0 or s[0] != ':' {
        if neg {
            off = -off
        }
        return (off, s, true)
    }
    let mutable secs: integer = 0
    (secs, s, ok) = tzset_num(s[1..], 0, 59)
    if not ok {
        return (0, "", false)
    }
    off += secs
    if neg {
        off = -off
    }
    return (off, s, true)
}

// RuleKind_inner is the kinds of rules that can be seen in a tzset string.
type RuleKind_inner = integer

const RULE_JULIAN_inner: RuleKind_inner = 0

const RULE_DOY_inner: RuleKind_inner = 1

const RULE_MONTH_WEEK_DAY_inner: RuleKind_inner = 2

// Rule_inner is a rule read from a tzset string.
struct Rule_inner {
    kind: RuleKind_inner,
    day: integer,
    week: integer,
    mon: integer,
    time: integer,
}

//x:linkname tzset_rule_inner time.tzsetRule
// tzset_rule_inner parses a rule from a tzset string.
// It returns the rule, and the remainder of the string, and reports success.
function tzset_rule_inner(mutable s: string) -> (Rule_inner, string, boolean) {
    let mutable r = Rule_inner {}
    if s.length() == 0 {
        return (Rule_inner {}, "", false)
    }
    let mutable ok = false
    if s[0] == 'J' {
        let mutable jday: integer = 0
        (jday, s, ok) = tzset_num(s[1..], 1, 365)
        if not ok {
            return (Rule_inner {}, "", false)
        }
        r.kind = RULE_JULIAN_inner
        r.day = jday
    } else if s[0] == 'M' {
        let mutable mon: integer = 0
        (mon, s, ok) = tzset_num(s[1..], 1, 12)
        if not ok or s.length() == 0 or s[0] != '.' {
            return (Rule_inner {}, "", false)
        }
        let mutable week: integer = 0
        (week, s, ok) = tzset_num(s[1..], 1, 5)
        if not ok or s.length() == 0 or s[0] != '.' {
            return (Rule_inner {}, "", false)
        }
        let mutable day: integer = 0
        (day, s, ok) = tzset_num(s[1..], 0, 6)
        if not ok {
            return (Rule_inner {}, "", false)
        }
        r.kind = RULE_MONTH_WEEK_DAY_inner
        r.day = day
        r.week = week
        r.mon = mon
    } else {
        let mutable day: integer = 0
        (day, s, ok) = tzset_num(s, 0, 365)
        if not ok {
            return (Rule_inner {}, "", false)
        }
        r.kind = RULE_DOY_inner
        r.day = day
    }
    if s.length() == 0 or s[0] != '/' {
        r.time = 2 * SECONDS_PER_HOUR
        return (r, s, true)
    }
    let (offset, _re_0_1, _re_1_2) = tzset_offset_inner(s[1..])
    s = _re_0_1
    ok = _re_1_2
    if not ok {
        return (Rule_inner {}, "", false)
    }
    r.time = offset
    return (r, s, true)
}

//x:linkname tzset_num time.tzsetNum
// tzset_num parses a number from a tzset string.
// It returns the number, and the remainder of the string, and reports success.
// The number must be between min and max.
function tzset_num(s: string, min: integer, max: integer) -> (integer, string, boolean) {
    let mutable num: integer = 0
    if s.length() == 0 {
        return (0, "", false)
    }
    num = 0
    for (i, r) in s {
        if r < '0' or r > '9' {
            if i == 0 or num < min {
                return (0, "", false)
            }
            return (num, s[i..], true)
        }
        num *= 10
        num += (r as integer) - '0'
        if num > max {
            return (0, "", false)
        }
    }
    if num < min {
        return (0, "", false)
    }
    return (num, "", true)
}

//x:linkname tzrule_time time.tzruleTime
// tzrule_time takes a year, a rule, and a timezone offset,
// and returns the number of seconds since the start of the year
// that the rule takes effect.
function tzrule_time(year: integer, r: Rule_inner, off: integer) -> integer {
    let mutable s: integer = 0
    when r.kind is {
        RULE_JULIAN_inner => {
            s = (r.day - 1) * SECONDS_PER_DAY
            if is_leap(year) and r.day >= 60 {
                s += SECONDS_PER_DAY
            }
        }
        RULE_DOY_inner => {
            s = r.day * SECONDS_PER_DAY
        }
        RULE_MONTH_WEEK_DAY_inner => {
            let m1 = (r.mon + 9) % 12 + 1
            let mutable yy0 = year
            if r.mon <= 2 {
                yy0 -= 1
            }
            let yy1 = yy0 / 100
            let yy2 = yy0 % 100
            let mutable dow = ((26 * m1 - 2) / 10 + 1 + yy2 + yy2 / 4 + yy1 / 4 - 2 * yy1) % 7
            if dow < 0 {
                dow += 7
            }
            let mutable d = r.day - dow
            if d < 0 {
                d += 7
            }
            {
                let mutable i = 1
                while i < r.week {
                    if d + 7 >= days_in_inner(r.mon as Month, year) {
                        break
                    }
                    d += 7
                    i += 1
                }
            }
            d += days_before(r.mon as Month)
            if is_leap(year) and r.mon > 2 {
                d += 1
            }
            s = d * SECONDS_PER_DAY
        }
    }
    return s + r.time - off
}

// Location.lookup_name returns information about the time zone with
// the given name (such as "EST") at the given pseudo-Unix time
// (what the given time of day would be in UTC).
function (mutable l: &Location).lookup_name(name: string, unix: int64) -> (integer, boolean) {
    let offset: integer = 0
    let ok: boolean = false
    l = l.get()
    for i in 0..<l.zone.length() {
        let zone = &l.zone[i]
        if zone.name == name {
            let (nam, offset, _, _, _) = l.lookup(unix - (zone.offset as int64))
            if nam == zone.name {
                return (offset, true)
            }
        }
    }
    for i in 0..<l.zone.length() {
        let zone = &l.zone[i]
        if zone.name == name {
            return (zone.offset, true)
        }
    }
    return (offset, ok)
}

//x:linkname err_location_inner time.errLocation
let err_location_inner = errors::new("time: invalid location name")

let mutable zoneinfo: &string

//x:linkname zoneinfo_once time.zoneinfoOnce
let mutable zoneinfo_once: sync::Once

//x:linkname load_location time.LoadLocation
// load_location returns a `Location` with the given name.
// If the name is "" or "UTC", LoadLocation returns `utc`.
// If the name is "Local", LoadLocation returns `local`.
// Otherwise, a new `Location` is created where the name is taken
// to be a location name corresponding to a file
// in the IANA Time Zone database, such as "America/New_York".
// LoadLocation looks for the IANA Time Zone database in the following
// locations in order:
// - the directory or uncompressed zip file named by the ZONEINFO environment variable
// - on a Unix system, the system standard installation location
// - $GOROOT/lib/time/zoneinfo.zip
// - the time/tzdata package, if it was imported
export function load_location(name: string) -> (&Location, Error) {
    if name == "" or name == "UTC" {
        return (utc, nil)
    }
    if name == "Local" {
        return (local, nil)
    }
    if contains_dot_dot(name) or name[0] == '/' or name[0] == '\\' {
        return (nil, err_location_inner)
    }
    zoneinfo_once.do(function() {
        let (mutable env, _) = syscall::getenv("ZONEINFO")
        zoneinfo = &env
    })
    let mutable first_err: Error = nil
    if *zoneinfo != "" {
        {
            let (zone_data, err) = load_tzinfo_from_dir_or_zip(*zoneinfo, name)
            if err == nil {
                {
                    let (z, err) = load_location_from_tz_data(name, zone_data)
                    if err == nil {
                        return (z, nil)
                    }
                }
                first_err = err
            } else if err != syscall::ENOENT {
                first_err = err
            }
        }
    }
    {
        let (z, err) = load_location_inner(name, platform_zone_sources)
        if err == nil {
            return (z, nil)
        } else if first_err == nil {
            first_err = err
        }
    }
    return (nil, first_err)
}

//x:linkname contains_dot_dot time.containsDotDot
// contains_dot_dot reports whether s contains "..".
function contains_dot_dot(s: string) -> boolean {
    if s.length() < 2 {
        return false
    }
    {
        let mutable i = 0
        while i < s.length() - 1 {
            if s[i] == '.' and s[i + 1] == '.' {
                return true
            }
            i += 1
        }
    }
    return false
}

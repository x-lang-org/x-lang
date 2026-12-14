// Copyright 2011 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.
// Parse Plan 9 timezone(2) files.

// Translated from go1.27.5 src/time/zoneinfo_plan9.go
module time

import syscall
import unsafe as _

//go:linkname platform_zone_sources time.platformZoneSources
let mutable platform_zone_sources: [string]

//go:linkname is_space time.isSpace
function is_space(r: character) -> boolean {
    return r == ' ' or r == '\t' or r == '\n'
}

// Copied from strings to avoid a dependency.
function fields(s: string) -> [string] {
    let mutable n = 0
    let mutable in_field = false
    for rune_val in s {
        let was_in_field = in_field
        in_field = not is_space(rune_val)
        if in_field and not was_in_field {
            n += 1
        }
    }
    let mutable a = ([string])::with_length(n)
    let mutable na = 0
    let mutable field_start = -1
    for (i, rune_val) in s {
        if is_space(rune_val) {
            if field_start >= 0 {
                a[na] = s[field_start..<i]
                na += 1
                field_start = -1
            }
        } else if field_start == -1 {
            field_start = i
        }
    }
    if field_start >= 0 {
        a[na] = s[field_start..]
    }
    return a
}

//go:linkname load_zone_data_plan9 time.loadZoneDataPlan9
function load_zone_data_plan9(s: string) -> (&Location, Error) {
    let mutable l: &Location = nil
    let mutable err: Error = nil
    let mutable f = fields(s)
    if f.length() < 4 {
        if f.length() == 2 and f[0] == "GMT" {
            return (utc, nil)
        }
        return (nil, err_bad_data)
    }
    let mutable zones: [Zone; 2] = ([Zone; 2])::zero()
    let mutable o: integer = 0
    (o, err) = atoi(f[1])
    if err != nil {
        return (nil, err_bad_data)
    }
    zones[0] = Zone { name: f[0], offset: o, is_dst: false }
    (o, err) = atoi(f[3])
    if err != nil {
        return (nil, err_bad_data)
    }
    zones[1] = Zone { name: f[2], offset: o, is_dst: true }
    let mutable tx: [ZoneTrans] = nil
    f = f[4..]
    {
        let mutable i = 0
        while i < f.length() {
            let mutable zi = 0
            if i % 2 == 0 {
                zi = 1
            }
            let (mutable t, err) = atoi(f[i])
            if err != nil {
                return (nil, err_bad_data)
            }
            t -= zones[0].offset
            tx = tx.appending(ZoneTrans { when: t as int64, index: zi as uint8 })
            i += 1
        }
    }
    l = &Location { zone: zones[..], tx: tx }
    let (sec, _, _) = runtime_now()
    for i in 0..<tx.length() {
        if tx[i].when <= sec and (i + 1 == tx.length() or sec < tx[i + 1].when) {
            l.cache_start = tx[i].when
            l.cache_end = OMEGA
            if i + 1 < tx.length() {
                l.cache_end = tx[i + 1].when
            }
            l.cache_zone = &l.zone[tx[i].index]
        }
    }
    return (l, nil)
}

//go:linkname load_zone_file_plan9 time.loadZoneFilePlan9
function load_zone_file_plan9(name: string) -> (&Location, Error) {
    let (b, err) = read_file(name)
    if err != nil {
        return (nil, err)
    }
    return load_zone_data_plan9(b as string)
}

//go:linkname init_local time.initLocal
function init_local() {
    let (t, ok) = syscall::getenv("timezone")
    if ok {
        {
            let (z, err) = load_zone_data_plan9(t)
            if err == nil {
                local_loc = *z
                return
            }
        }
    } else {
        {
            let (z, err) = load_zone_file_plan9("/adm/timezone/local")
            if err == nil {
                local_loc = *z
                local_loc.name = "Local"
                return
            }
        }
    }
    local_loc.name = "UTC"
}

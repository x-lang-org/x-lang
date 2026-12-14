// Copyright 2016 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.
// Parse the "tzdata" packed timezone file used on Android.
// The format is lifted from ZoneInfoDB.java and ZoneInfo.java in
// java/libcore/util in the AOSP.

// Translated from go1.27.5 src/time/zoneinfo_android.go
module time

import errors
import syscall
import unsafe as _

//go:linkname platform_zone_sources time.platformZoneSources
let platform_zone_sources = ["/system/usr/share/zoneinfo/tzdata", "/data/misc/zoneinfo/current/tzdata"]

//go:linkname init_local time.initLocal
function init_local() {
    local_loc = *utc
}

function init() {
    load_tzinfo_from_tzdata = android_load_tzinfo_from_tzdata
}

//go:linkname allow_goroot_source time.allowGorootSource
let allow_goroot_source = true

//go:linkname goroot_zone_source time.gorootZoneSource
function goroot_zone_source(goroot: string) -> (string, boolean) {
    if goroot == "" or not allow_goroot_source {
        return ("", false)
    }
    return (goroot + "/lib/time/zoneinfo.zip", true)
}

//go:linkname android_load_tzinfo_from_tzdata time.androidLoadTzinfoFromTzdata
function android_load_tzinfo_from_tzdata(file: string, name: string) -> ([byte], Error) {
    const HEADERSIZE = 12 + 3 * 4
    const NAMESIZE = 40
    const ENTRYSIZE = NAMESIZE + 3 * 4
    if name.length() > NAMESIZE {
        return (nil, errors::new(name + " is longer than the maximum zone name length (40 bytes)"))
    }
    let (fd, err) = open(file)
    if err != nil {
        return (nil, err)
    }
    defer closefd(fd)
    let mutable buf = ([byte])::with_length(HEADERSIZE)
    {
        let err = preadn(fd, buf, 0)
        if err != nil {
            return (nil, errors::new("corrupt tzdata file " + file))
        }
    }
    let mutable d = DataIO { p: buf, error: false }
    {
        let magic = d.read(6)
        if magic as string != "tzdata" {
            return (nil, errors::new("corrupt tzdata file " + file))
        }
    }
    d = DataIO { p: buf[12..], error: false }
    let (index_off, _) = d.big4()
    let (data_off, _) = d.big4()
    let index_size = data_off - index_off
    let entrycount = index_size / ENTRYSIZE
    buf = ([byte])::with_length(index_size)
    {
        let err = preadn(fd, buf, index_off as integer)
        if err != nil {
            return (nil, errors::new("corrupt tzdata file " + file))
        }
    }
    {
        let mutable i = 0
        while i < entrycount as integer {
            let entry = buf[i * ENTRYSIZE..<(i + 1) * ENTRYSIZE]
            if entry[..<name.length()] as string != name {
                i += 1
                continue
            }
            let mutable d = DataIO { p: entry[NAMESIZE..], error: false }
            let (off, _) = d.big4()
            let (size, _) = d.big4()
            let buf = ([byte])::with_length(size)
            {
                let err = preadn(fd, buf, (off + data_off) as integer)
                if err != nil {
                    return (nil, errors::new("corrupt tzdata file " + file))
                }
            }
            return (buf, nil)
            i += 1
        }
    }
    return (nil, syscall::ENOENT)
}
